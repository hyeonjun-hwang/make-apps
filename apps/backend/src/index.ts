import { createApp } from './app'
import { neonDb } from './lib/db'
import { remoteKeys } from './middleware/auth'

/** 모든 앱이 함께 쓰는 공통 백엔드. 라우트 목록은 src/app.ts 참고. */
export default createApp({ dbFactory: neonDb, getKeys: remoteKeys })
