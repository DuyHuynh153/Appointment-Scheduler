import react from "@vitejs/plugin-react";
import { defineConfig } from "vite";

// The UI always calls the relative path /api, so the browser sees one origin
// and the API needs no CORS. API_URL points the proxy at another backend.
const proxy = { "/api": process.env.API_URL ?? "http://localhost:8000" };

// Set by ui-deploy.yml. Each release lives in its own folder on S3, so its
// asset URLs must include the version. Local builds are served from "/".
const version = process.env.VITE_APP_VERSION;

export default defineConfig({
  base: version ? `/releases/${version}/` : "/",
  plugins: [react()],
  server: { port: 5173, proxy },
  preview: { proxy },
});
