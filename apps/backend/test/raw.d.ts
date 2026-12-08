// Vite/vitest의 `?raw` import: 파일 내용을 문자열로 가져온다(테스트에서 마이그레이션 SQL 읽기).
declare module '*?raw' {
  const content: string
  export default content
}
