import { StrictMode } from "react"
import { createRoot } from "react-dom/client"
import { Toaster } from "@/components/ui/sonner"
import App from "./App"
import "./index.css"

const koyu = window.matchMedia("(prefers-color-scheme: dark)")
const tema = () => document.documentElement.classList.toggle("dark", koyu.matches)
tema()
koyu.addEventListener("change", tema)

createRoot(document.getElementById("root")!).render(
  <StrictMode>
    <App />
    <Toaster position="bottom-right" />
  </StrictMode>,
)
