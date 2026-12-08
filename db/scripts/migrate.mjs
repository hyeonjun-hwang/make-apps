// DB 마이그레이션 적용 스크립트: npm --prefix db run migrate (또는 melos run db:migrate)
// - migrations/*.sql 을 이름순으로, 아직 적용 안 된 것만 하나씩 트랜잭션으로 적용한다.
// - 적용 기록은 public.schema_migrations 테이블에 남는다(같은 파일은 다시 실행하지 않음).
// - DATABASE_URL은 db/.env 에서 읽는다(node --env-file-if-exists=.env).
// - 전제: Neon 콘솔에서 Data API(Use Neon Auth)를 먼저 켠다(0002가 authenticated 역할과 auth.user_id()를 쓴다).
import { readdir, readFile } from 'node:fs/promises'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { Client } from '@neondatabase/serverless'

const migrationsDir = join(dirname(fileURLToPath(import.meta.url)), '..', 'migrations')

const databaseUrl = process.env.DATABASE_URL
if (!databaseUrl) {
  console.error('DATABASE_URL이 없어요. db/.env 에 Neon 연결 문자열(neondb_owner)을 넣어 주세요.')
  process.exit(1)
}

// Node 22+ 는 WebSocket이 내장돼 있어 별도 설정이 필요 없다.
const client = new Client(databaseUrl)

const main = async () => {
  await client.connect()
  await client.query(
    'CREATE TABLE IF NOT EXISTS schema_migrations (name text PRIMARY KEY, applied_at timestamptz NOT NULL DEFAULT now())',
  )

  const files = (await readdir(migrationsDir)).filter((f) => f.endsWith('.sql')).sort()
  const { rows } = await client.query('SELECT name FROM schema_migrations')
  const done = new Set(rows.map((r) => r.name))

  const applied = []
  const skipped = []
  for (const name of files) {
    if (done.has(name)) {
      skipped.push(name)
      continue
    }
    const sql = await readFile(join(migrationsDir, name), 'utf8')
    try {
      await client.query('BEGIN')
      // 파라미터 없이 보내면 여러 문장을 한 번에 실행할 수 있다(단순 쿼리 프로토콜).
      await client.query(sql)
      await client.query('INSERT INTO schema_migrations (name) VALUES ($1)', [name])
      await client.query('COMMIT')
      applied.push(name)
    } catch (err) {
      await client.query('ROLLBACK').catch(() => {})
      console.error(`마이그레이션 실패: ${name}`)
      console.error(err instanceof Error ? err.message : err)
      process.exitCode = 1
      return
    }
  }

  console.log(`적용함 (${applied.length}): ${applied.join(', ') || '-'}`)
  console.log(`건너뜀 (${skipped.length}): ${skipped.join(', ') || '-'}`)

  // Data API(PostgREST 호환)에 스키마 캐시 새로고침을 요청한다(지원하지 않으면 무시).
  await client.query("NOTIFY pgrst, 'reload schema'").catch(() => {})
  console.log("Neon 콘솔 Data API에서 'Refresh schema cache'를 누르세요 (새 함수·테이블이 API에 보이게).")
}

try {
  await main()
} catch (err) {
  console.error('마이그레이션 중 오류가 발생했어요.')
  console.error(err instanceof Error ? err.message : err)
  process.exitCode = 1
} finally {
  await client.end().catch(() => {})
}
