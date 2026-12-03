import { createInertiaApp } from '@inertiajs/react'
import Home from '../pages/home/index.jsx'
import ProductsIndex from '../pages/products/index.jsx'
import ProductsShow from '../pages/products/show.jsx'
import AlertsIndex from '../pages/alerts/index.jsx'

// Manual page registry: esbuild has no import.meta.glob, so every Inertia page
// is listed here by its controller/action name (architecture.md §4).
const pages = {
  'home/index': Home,
  'products/index': ProductsIndex,
  'products/show': ProductsShow,
  'alerts/index': AlertsIndex,
}

createInertiaApp({
  resolve: (name) => pages[name],

  serverHead: true,

  title: (title) => title || "Dip",

  strictMode: true,

  defaults: {
    form: {
      forceIndicesArrayFormatInFormData: false,
      withAllErrors: true,
    },
    visitOptions: () => {
      return { queryStringArrayFormat: "brackets" }
    },
  },
}).catch((error) => {
  // This ensures this entrypoint is only loaded on Inertia pages
  // by checking for the presence of the root element (#app by default).
  if (document.getElementById("app")) {
    throw error
  } else {
    console.error(
      "Missing root element.\n\n" +
      "If you see this error, it probably means you loaded Inertia.js on non-Inertia pages.",
    )
  }
})
