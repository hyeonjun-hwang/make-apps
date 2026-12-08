-- 0003_pull_security_definer: workout_sync_pull 을 SECURITY DEFINER 로 바꾼다.
-- 이유(실제 Neon 인스턴스에서 확인, 2026-11-02):
--   auth 스키마(pg_session_jwt)는 cloud_admin 소유이고 authenticated 에게 USAGE 권한이 없다.
--   - RLS 정책 안의 auth.user_id() 는 정책을 만들 때(소유자 권한으로) 이름이 풀려 저장되므로 동작한다.
--   - SECURITY DEFINER 함수(push, delete_my_account)는 neondb_owner 권한으로 이름을 풀어 동작한다.
--   - SECURITY INVOKER plpgsql 함수는 실행할 때 호출자(authenticated) 권한으로 'auth.user_id' 이름을 풀어서
--     "permission denied for schema auth"(SQLSTATE 42501, Data API HTTP 403)가 난다.
--   neondb_owner 는 auth 스키마 권한을 줄 수 없으므로 pull 도 DEFINER 로 실행한다.
--   함수 본문의 모든 SELECT 는 이미 user_id = auth.user_id() (exercises 는 OR user_id IS NULL)로 직접 제한한다.
--   API 계약(URL·인자·응답)은 그대로다.
ALTER FUNCTION public.workout_sync_pull(bigint, int) SECURITY DEFINER;
REVOKE ALL ON FUNCTION public.workout_sync_pull(bigint, int) FROM PUBLIC, anonymous;
GRANT EXECUTE ON FUNCTION public.workout_sync_pull(bigint, int) TO authenticated;
