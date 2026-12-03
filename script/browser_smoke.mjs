// Drives a real browser over every Inertia route and fails when a page does
// not render.
//
// The Rails test suite only sees the server half of Inertia. The response is
// still a 200 with a correct page payload when the JavaScript bundle cannot
// render, so a broken bundle leaves the user on a blank page and every
// server-side assertion passes. This catches that class of failure: a missing
// React runtime, a page component missing from the registry, a broken import.
//
// Usage: node script/browser_smoke.mjs <base-url> <route> [route...]
//        SMOKE_BASE_URL and SMOKE_ROUTES are honoured as alternatives.

import puppeteer from 'puppeteer'

// The products page has one form. "Add product" posts to /products and the
// controller reads the payload with params.require(:product), so the form
// data must be nested under "product". Inertia sends whatever shape the page
// hands it, so a flat payload answers 400 (ActionController::ParameterMissing)
// and no server-side assertion notices. This drives the form and checks the
// payload the browser really sends.
const FORM_PATH = '/products'
const FORM_INPUT = '#product-url'
const FORM_SUBMIT = 'form button[type="submit"]'
// Not an amazon.com.mx URL on purpose: the controller rejects it with a 422
// and inline errors without scraping anything, so the run stays hermetic.
// The failure this catches is a 400.
const FORM_URL = 'https://example.com/dp/B0SMOKE01'

const [ baseUrl, ...argvRoutes ] = process.argv.slice(2)
const routes =
  argvRoutes.length > 0
    ? argvRoutes
    : (process.env.SMOKE_ROUTES ?? '/,/products,/alerts').split(',').filter(Boolean)

if (!baseUrl) {
  console.error('usage: node script/browser_smoke.mjs <base-url> [route...]')
  process.exit(2)
}

// The app's own assets are what matter here. Third-party requests (the
// product images point at a CDN) are aborted so the run stays hermetic and
// does not wait on someone else's server.
const isSameOrigin = (url) => url.startsWith(baseUrl)

// The POST the products form sends. Its status and body are checked by
// checkProductForm, so the generic error listener leaves it alone.
const isFormPost = (response) => {
  const request = response.request()
  return request.method() === 'POST' && new URL(response.url()).pathname === FORM_PATH
}

// Fills the add-product form and checks what the browser sent.
//
// Returns a description of the problem, or null when the form behaves. The
// payload is the point: the controller reads params.require(:product), so the
// form must nest its data under "product".
async function checkProductForm(page) {
  let payload = null
  let status = null

  const onRequest = (request) => {
    if (request.method() === 'POST' && new URL(request.url()).pathname === FORM_PATH) {
      payload = request.postData()
    }
  }
  const onResponse = (response) => {
    if (isFormPost(response)) status = response.status()
  }

  page.on('request', onRequest)
  page.on('response', onResponse)

  try {
    await page.waitForSelector(FORM_INPUT, { timeout: 10000 })
    await page.click(FORM_INPUT)
    await page.type(FORM_INPUT, FORM_URL)
    await Promise.all([
      page.waitForResponse(isFormPost, { timeout: 15000 }),
      page.click(FORM_SUBMIT),
    ])
  } catch (error) {
    return `the form did not submit: ${error.message}`
  } finally {
    page.off('request', onRequest)
    page.off('response', onResponse)
  }

  if (payload === null) return 'the form sent no POST to /products'
  if (status === null) return 'the form POST never answered'

  let body
  try {
    body = JSON.parse(payload)
  } catch {
    return `the form posted a body that is not JSON: ${payload}`
  }

  if (body?.product?.url !== FORM_URL) {
    return `the form posted ${payload}, but the controller reads params.require(:product)`
  }
  if (status === 400) {
    return 'the form payload was rejected with 400 (ActionController::ParameterMissing)'
  }
  if (status !== 422) {
    return `the form answered HTTP ${status}, expected 422`
  }

  return null
}

const browser = await puppeteer.launch({
  headless: true,
  args: ['--no-sandbox', '--disable-dev-shm-usage'],
}).catch((error) => {
  console.error(`smoke: could not launch a browser: ${error.message}`)
  console.error('smoke: install one with `npx puppeteer browsers install chrome`.')
  process.exit(2)
})

let failed = false

for (const route of routes) {
  const page = await browser.newPage()
  const problems = []

  await page.setRequestInterception(true)
  page.on('request', (request) => {
    if (isSameOrigin(request.url())) {
      request.continue()
    } else {
      request.abort()
    }
  })

  page.on('pageerror', (error) => problems.push(`pageerror: ${error.message}`))
  page.on('console', (message) => {
    // "Failed to load resource" is the browser's own network log; the
    // response listener below already covers the ones that matter.
    if (message.type() === 'error' && !message.text().includes('Failed to load resource')) {
      problems.push(`console.error: ${message.text()}`)
    }
  })
  page.on('response', (response) => {
    if (response.status() >= 400 && isSameOrigin(response.url())) {
      // The form POST is expected to fail validation (422). checkProductForm
      // asserts its status and payload, so it is not a problem here.
      if (isFormPost(response)) return
      problems.push(`HTTP ${response.status()}: ${response.url()}`)
    }
  })
  page.on('requestfailed', (request) => {
    if (isSameOrigin(request.url())) {
      problems.push(`request failed: ${request.url()}`)
    }
  })

  try {
    const response = await page.goto(baseUrl + route, {
      waitUntil: 'domcontentloaded',
      timeout: 30000,
    })

    // React mounts into #app. An empty #app means the bundle never ran.
    await page
      .waitForFunction(() => document.getElementById('app')?.innerHTML.length > 0, {
        timeout: 15000,
      })
      .catch(() => problems.push('#app is empty, the page did not render'))

    const rendered = await page.evaluate(() => {
      const root = document.getElementById('app')
      return {
        html: root?.innerHTML ?? '',
        text: (document.body.innerText ?? '').trim(),
      }
    })

    const status = response?.status()
    if (status !== 200) problems.push(`the page answered HTTP ${status}`)
    if (rendered.text.length === 0) problems.push('the page shows no text')

    // The add-product form is only on the products page.
    if (route === FORM_PATH) {
      const failure = await checkProductForm(page)
      if (failure) problems.push(failure)
    }

    if (problems.length > 0) {
      failed = true
      console.error(`FAIL ${route}: ${problems.join('; ')}`)
    } else {
      console.log(`ok   ${route}`)
    }
  } catch (error) {
    failed = true
    console.error(`FAIL ${route}: ${error.message}`)
  } finally {
    await page.close()
  }
}

await browser.close()
process.exit(failed ? 1 : 0)
