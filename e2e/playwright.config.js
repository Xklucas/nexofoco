import { defineConfig } from "@playwright/test";

export default defineConfig({
    testDir: "./tests",
    use: {
        baseURL: process.env.E2E_BASE_URL ?? "http://127.0.0.1:4000",
        trace: "retain-on-failure"
    }
});
