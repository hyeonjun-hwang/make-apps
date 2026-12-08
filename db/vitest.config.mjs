import { defineConfig } from 'vitest/config'

// PGlite(WASM Postgres)는 파일마다 새로 띄우므로 병렬 실행 시 시작이 느리다.
export default defineConfig({
  test: {
    hookTimeout: 120_000,
    testTimeout: 60_000,
  },
})
