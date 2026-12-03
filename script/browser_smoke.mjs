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
