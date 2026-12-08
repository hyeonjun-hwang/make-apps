-- 0002_data_api: 앱이 Neon Data API(PostgREST 호환)로 직접 접근하기 위한 권한·RLS·RPC
-- 전제: Neon 콘솔에서 Data API(Use Neon Auth)를 먼저 켠다 → 역할 authenticated/anonymous/authenticator,
--       pg_session_jwt 확장(auth.user_id())이 생긴다. 이 파일은 0001_workout.sql 위에 적용한다.
-- 원칙: 테이블은 SELECT만 노출(RLS로 내 행 + 기본 종목). 쓰기는 RPC(workout_sync_push, delete_my_account)로만.

-- 0. 콘솔 "Grant public schema access" 기본 권한이 있었더라도 모두 걷어낸다
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM authenticated, anonymous;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM authenticated, anonymous;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, authenticated, anonymous;
ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE ALL ON TABLES FROM authenticated, anonymous;
ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE ALL ON SEQUENCES FROM authenticated, anonymous;
ALTER DEFAULT PRIVILEGES REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO authenticated;

-- 마이그레이션 기록 테이블은 API로 절대 안 보이게
ALTER TABLE IF EXISTS public.schema_migrations ENABLE ROW LEVEL SECURITY;

-- 0-1. 0001의 트리거 함수: search_path 고정 + 시퀀스 이름을 스키마까지 적는다
--      (search_path = '' 인 RPC 안에서 트리거가 돌 때 'workout_server_seq'를 못 찾는 문제 방지)
CREATE OR REPLACE FUNCTION public.workout_bump_server_seq() RETURNS trigger
LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
  NEW.server_seq := nextval('public.workout_server_seq');
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.workout_bump_server_seq() FROM PUBLIC;

-- 1. user_id 기본값 = 토큰의 sub (RPC는 항상 명시적으로 넣지만, 안전망)
ALTER TABLE public.workout_exercises         ALTER COLUMN user_id SET DEFAULT auth.user_id();
ALTER TABLE public.workout_workouts          ALTER COLUMN user_id SET DEFAULT auth.user_id();
ALTER TABLE public.workout_workout_exercises ALTER COLUMN user_id SET DEFAULT auth.user_id();
ALTER TABLE public.workout_sets              ALTER COLUMN user_id SET DEFAULT auth.user_id();

-- 2. RLS + 읽기 정책 (쓰기 정책·쓰기 GRANT 없음 → 직접 INSERT/UPDATE/DELETE 불가)
ALTER TABLE public.workout_exercises         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.workout_workouts          ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.workout_workout_exercises ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.workout_sets              ENABLE ROW LEVEL SECURITY;

CREATE POLICY workout_exercises_read ON public.workout_exercises
  FOR SELECT TO authenticated
  USING (user_id IS NULL OR user_id = (SELECT auth.user_id()));
CREATE POLICY workout_workouts_read ON public.workout_workouts
  FOR SELECT TO authenticated
  USING (user_id = (SELECT auth.user_id()));
CREATE POLICY workout_workout_exercises_read ON public.workout_workout_exercises
  FOR SELECT TO authenticated
  USING (user_id = (SELECT auth.user_id()));
CREATE POLICY workout_sets_read ON public.workout_sets
  FOR SELECT TO authenticated
  USING (user_id = (SELECT auth.user_id()));

GRANT SELECT ON public.workout_exercises, public.workout_workouts,
                public.workout_workout_exercises, public.workout_sets TO authenticated;

-- 3. 내부 함수 전용 스키마 (Data API에 노출하지 않음: 노출 스키마는 public만)
CREATE SCHEMA IF NOT EXISTS workout_private;
REVOKE ALL ON SCHEMA workout_private FROM PUBLIC;

CREATE FUNCTION workout_private.is_uuid(v jsonb) RETURNS boolean
LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
  SELECT COALESCE(jsonb_typeof(v) = 'string'
    AND (v #>> '{}') ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$', false)
$$;

-- ISO-8601(오프셋 필수) → 밀리초로 자른 timestamptz. 틀리면 NULL
CREATE FUNCTION workout_private.parse_ts(v jsonb) RETURNS timestamptz
LANGUAGE plpgsql STABLE SET search_path = '' AS $$
BEGIN
  IF v IS NULL OR jsonb_typeof(v) <> 'string'
     OR (v #>> '{}') !~ '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,9})?(Z|[+-]\d{2}:\d{2})$' THEN
    RETURN NULL;
  END IF;
  RETURN date_trunc('milliseconds', (v #>> '{}')::timestamptz);
EXCEPTION WHEN others THEN
  RETURN NULL;
END;
$$;

-- 0 이상 정수인지(JSON number)
CREATE FUNCTION workout_private.is_int_in(v jsonb, lo int, hi int) RETURNS boolean
LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
  SELECT COALESCE(jsonb_typeof(v) = 'number'
    AND (v #>> '{}')::numeric = trunc((v #>> '{}')::numeric)
    AND (v #>> '{}')::numeric BETWEEN lo AND hi, false)
$$;

-- 행 하나 검사. 통과하면 NULL, 아니면 {"code","message"} (ARCHITECTURE §3.2 + §9.2 규칙)
CREATE FUNCTION workout_private.check_row(tbl text, r jsonb, now_ts timestamptz) RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path = '' AS $$
DECLARE
  m_generic  constant text := '저장할 수 없는 값이 있어요';
  m_exercise constant text := '운동 이름·부위·기록 방식을 확인해 주세요';
  m_workout  constant text := '날짜나 메모를 확인해 주세요';
  m_future   constant text := '미래 날짜는 기록할 수 없어요';
  m_position constant text := '순서 값이 올바르지 않아요';
  m_set      constant text := '무게는 0~999.75kg(0.25 단위), 횟수는 1~999로 입력해 주세요';
  v_name text;
  v_date date;
  v_w numeric;
BEGIN
  IF jsonb_typeof(r) IS DISTINCT FROM 'object' OR NOT workout_private.is_uuid(r -> 'id') THEN
    RETURN jsonb_build_object('code', 'invalid_value', 'message', m_generic);
  END IF;
  IF workout_private.parse_ts(r -> 'created_at') IS NULL
     OR workout_private.parse_ts(r -> 'updated_at') IS NULL
     OR workout_private.parse_ts(r -> 'updated_at') > now_ts + interval '10 minutes'
     OR (COALESCE(jsonb_typeof(r -> 'deleted_at'), 'null') <> 'null'
         AND workout_private.parse_ts(r -> 'deleted_at') IS NULL) THEN
    RETURN jsonb_build_object('code', 'invalid_value', 'message', m_generic);
  END IF;

  IF tbl = 'exercises' THEN
    IF jsonb_typeof(r -> 'name') IS DISTINCT FROM 'string' THEN
      RETURN jsonb_build_object('code', 'invalid_value', 'message', m_exercise);
    END IF;
    v_name := regexp_replace(r ->> 'name', '^\s+|\s+$', '', 'g');
    IF char_length(v_name) NOT BETWEEN 1 AND 30
       OR COALESCE(r ->> 'body_part', '') NOT IN ('chest','back','legs','shoulders','arms','abs','other')
       OR COALESCE(r ->> 'record_type', '') NOT IN ('weight_reps','reps_only')
       OR COALESCE(jsonb_typeof(r -> 'is_hidden'), 'null') NOT IN ('boolean', 'null') THEN
      RETURN jsonb_build_object('code', 'invalid_value', 'message', m_exercise);
    END IF;

  ELSIF tbl = 'workouts' THEN
    IF jsonb_typeof(r -> 'workout_date') IS DISTINCT FROM 'string'
       OR (r ->> 'workout_date') !~ '^\d{4}-\d{2}-\d{2}$' THEN
      RETURN jsonb_build_object('code', 'invalid_value', 'message', m_workout);
    END IF;
    BEGIN
      v_date := (r ->> 'workout_date')::date;
    EXCEPTION WHEN others THEN
      RETURN jsonb_build_object('code', 'invalid_value', 'message', m_workout);
    END;
    IF to_char(v_date, 'YYYY-MM-DD') <> (r ->> 'workout_date')
       OR COALESCE(jsonb_typeof(r -> 'memo'), 'null') NOT IN ('string', 'null')
       OR char_length(COALESCE(r ->> 'memo', '')) > 1000 THEN
      RETURN jsonb_build_object('code', 'invalid_value', 'message', m_workout);
    END IF;
    IF v_date > (now_ts AT TIME ZONE 'UTC')::date + 1 THEN
      RETURN jsonb_build_object('code', 'invalid_value', 'message', m_future);
    END IF;

  ELSIF tbl = 'workout_exercises' THEN
    IF NOT workout_private.is_uuid(r -> 'workout_id') OR NOT workout_private.is_uuid(r -> 'exercise_id') THEN
      RETURN jsonb_build_object('code', 'invalid_value', 'message', m_generic);
    END IF;
    IF NOT workout_private.is_int_in(r -> 'position', 0, 999) THEN
      RETURN jsonb_build_object('code', 'invalid_value', 'message', m_position);
    END IF;

  ELSIF tbl = 'sets' THEN
    IF NOT workout_private.is_uuid(r -> 'workout_exercise_id') THEN
      RETURN jsonb_build_object('code', 'invalid_value', 'message', m_generic);
    END IF;
    IF NOT workout_private.is_int_in(r -> 'position', 0, 999) THEN
      RETURN jsonb_build_object('code', 'invalid_value', 'message', m_position);
    END IF;
    IF COALESCE(jsonb_typeof(r -> 'weight_kg'), 'null') <> 'null' THEN
      IF jsonb_typeof(r -> 'weight_kg') <> 'number' THEN
        RETURN jsonb_build_object('code', 'invalid_value', 'message', m_set);
      END IF;
      v_w := (r ->> 'weight_kg')::numeric;
      IF v_w < 0 OR v_w > 999.75 OR mod(v_w * 4, 1) <> 0 THEN
        RETURN jsonb_build_object('code', 'invalid_value', 'message', m_set);
      END IF;
    END IF;
    IF COALESCE(jsonb_typeof(r -> 'reps'), 'null') <> 'null'
       AND NOT workout_private.is_int_in(r -> 'reps', 1, 999) THEN
      RETURN jsonb_build_object('code', 'invalid_value', 'message', m_set);
    END IF;
    IF COALESCE(jsonb_typeof(r -> 'is_completed'), 'null') NOT IN ('boolean', 'null')
       OR (COALESCE((r ->> 'is_completed')::boolean, false)
           AND COALESCE(jsonb_typeof(r -> 'reps'), 'null') = 'null') THEN
      RETURN jsonb_build_object('code', 'invalid_value', 'message', m_set);
    END IF;
  END IF;
  RETURN NULL;
END;
$$;

REVOKE ALL ON ALL FUNCTIONS IN SCHEMA workout_private FROM PUBLIC;

-- 4. RPC: push (SECURITY DEFINER — 남의 행 id를 'forbidden'으로 판정하려면 RLS 밖에서 봐야 하고,
--    테이블 쓰기 권한을 authenticated에 주지 않기 위해. 모든 문장이 v_uid로 직접 제한한다.)
CREATE FUNCTION public.workout_sync_push(rows jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_uid text := auth.user_id();
  v_now timestamptz := now();
  v_t text;
  v_total int := 0;
  v_applied jsonb;
  v_ignored jsonb;
  v_rejected jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION '로그인이 필요해요' USING ERRCODE = '42501';
  END IF;
  IF rows IS NULL OR jsonb_typeof(rows) <> 'object' THEN
    RAISE EXCEPTION '요청 형식이 올바르지 않아요' USING ERRCODE = '22023', DETAIL = 'invalid_body';
  END IF;
  FOREACH v_t IN ARRAY ARRAY['exercises', 'workouts', 'workout_exercises', 'sets'] LOOP
    IF rows ? v_t THEN
      IF jsonb_typeof(rows -> v_t) <> 'array' THEN
        RAISE EXCEPTION '요청 형식이 올바르지 않아요' USING ERRCODE = '22023', DETAIL = 'invalid_body';
      END IF;
      v_total := v_total + jsonb_array_length(rows -> v_t);
    END IF;
  END LOOP;
  IF v_total > 500 THEN
    RAISE EXCEPTION '한 번에 보낼 수 있는 양(500행)을 넘었어요' USING ERRCODE = '22023', DETAIL = 'too_many_rows';
  END IF;

  -- 같은 사용자의 push·계정 삭제를 직렬화 (커밋 순서 = server_seq 순서)
  PERFORM pg_advisory_xact_lock(hashtextextended(v_uid, 0));

  DROP TABLE IF EXISTS pg_temp.workout_push;
  CREATE TEMP TABLE workout_push ON COMMIT DROP AS
  SELECT t.tbl, t.tord, e.ord, e.r,
         CASE WHEN jsonb_typeof(e.r -> 'id') = 'string' THEN e.r ->> 'id' END AS raw_id,
         workout_private.check_row(t.tbl, e.r, v_now) AS err,
         NULL::uuid AS id, NULL::timestamptz AS updated_at, NULL::text AS status
  FROM unnest(ARRAY['exercises', 'workouts', 'workout_exercises', 'sets']) WITH ORDINALITY AS t(tbl, tord)
  CROSS JOIN LATERAL jsonb_array_elements(COALESCE(rows -> t.tbl, '[]'::jsonb)) WITH ORDINALITY AS e(r, ord);

  UPDATE pg_temp.workout_push SET status = 'rejected' WHERE err IS NOT NULL;
  UPDATE pg_temp.workout_push
     SET status = 'candidate', id = lower(raw_id)::uuid, updated_at = workout_private.parse_ts(r -> 'updated_at')
   WHERE err IS NULL;

  -- 같은 배치 안 같은 id: updated_at이 가장 늦은 것(동률이면 먼저 나온 것)만, 나머지는 ignored
  UPDATE pg_temp.workout_push p SET status = 'ignored'
    FROM (SELECT tbl, ord, row_number() OVER (PARTITION BY tbl, id ORDER BY updated_at DESC, ord) AS rn
            FROM pg_temp.workout_push WHERE status = 'candidate') d
   WHERE p.tbl = d.tbl AND p.ord = d.ord AND d.rn > 1;

  -- 이미 있는 id인데 소유자가 다름(기본 종목 포함) → forbidden
  UPDATE pg_temp.workout_push p
     SET status = 'rejected', err = jsonb_build_object('code', 'forbidden', 'message', '수정할 수 없는 기록이에요')
   WHERE p.status = 'candidate' AND (
        (p.tbl = 'exercises' AND EXISTS (SELECT 1 FROM public.workout_exercises x
                                          WHERE x.id = p.id AND x.user_id IS DISTINCT FROM v_uid))
     OR (p.tbl = 'workouts' AND EXISTS (SELECT 1 FROM public.workout_workouts x
                                         WHERE x.id = p.id AND x.user_id IS DISTINCT FROM v_uid))
     OR (p.tbl = 'workout_exercises' AND EXISTS (SELECT 1 FROM public.workout_workout_exercises x
                                                  WHERE x.id = p.id AND x.user_id IS DISTINCT FROM v_uid))
     OR (p.tbl = 'sets' AND EXISTS (SELECT 1 FROM public.workout_sets x
                                     WHERE x.id = p.id AND x.user_id IS DISTINCT FROM v_uid)));

  -- workouts: 같은 날짜에 다른 id가 서버에 있거나, 배치 안에서 앞서 나온 다른 id가 있으면 workout_date_conflict
  UPDATE pg_temp.workout_push p
     SET status = 'rejected',
         err = jsonb_build_object('code', 'workout_date_conflict', 'message', '같은 날짜의 기록이 이미 있어요')
   WHERE p.tbl = 'workouts' AND p.status = 'candidate' AND (
        EXISTS (SELECT 1 FROM public.workout_workouts w
                 WHERE w.user_id = v_uid AND w.workout_date = (p.r ->> 'workout_date')::date AND w.id <> p.id)
     OR EXISTS (SELECT 1 FROM pg_temp.workout_push q
                 WHERE q.tbl = 'workouts' AND q.status = 'candidate' AND q.ord < p.ord AND q.id <> p.id
                   AND (q.r ->> 'workout_date') = (p.r ->> 'workout_date')
                   AND NOT EXISTS (SELECT 1 FROM public.workout_workouts w2
                                    WHERE w2.user_id = v_uid AND w2.workout_date = (q.r ->> 'workout_date')::date
                                      AND w2.id <> q.id)));

  -- upsert (LWW: 서버 행보다 updated_at이 늦을 때만). created_at은 갱신하지 않음.
  WITH up AS (
    INSERT INTO public.workout_exercises AS t
           (id, user_id, name, body_part, record_type, is_hidden, created_at, updated_at, deleted_at)
    SELECT p.id, v_uid, regexp_replace(p.r ->> 'name', '^\s+|\s+$', '', 'g'), p.r ->> 'body_part', p.r ->> 'record_type',
           COALESCE((p.r ->> 'is_hidden')::boolean, false),
           workout_private.parse_ts(p.r -> 'created_at'), p.updated_at, workout_private.parse_ts(p.r -> 'deleted_at')
      FROM pg_temp.workout_push p WHERE p.tbl = 'exercises' AND p.status = 'candidate'
    ON CONFLICT (id) DO UPDATE SET
      name = EXCLUDED.name, body_part = EXCLUDED.body_part, record_type = EXCLUDED.record_type,
      is_hidden = EXCLUDED.is_hidden, updated_at = EXCLUDED.updated_at, deleted_at = EXCLUDED.deleted_at
    WHERE t.user_id = EXCLUDED.user_id AND t.updated_at < EXCLUDED.updated_at
    RETURNING t.id)
  UPDATE pg_temp.workout_push p SET status = 'applied'
    FROM up WHERE p.tbl = 'exercises' AND p.status = 'candidate' AND p.id = up.id;

  WITH up AS (
    INSERT INTO public.workout_workouts AS t
           (id, user_id, workout_date, memo, created_at, updated_at, deleted_at)
    SELECT p.id, v_uid, (p.r ->> 'workout_date')::date, p.r ->> 'memo',
           workout_private.parse_ts(p.r -> 'created_at'), p.updated_at, workout_private.parse_ts(p.r -> 'deleted_at')
      FROM pg_temp.workout_push p
     WHERE p.tbl = 'workouts' AND p.status = 'candidate'
       AND NOT EXISTS (SELECT 1 FROM public.workout_workouts w
                        WHERE w.user_id = v_uid AND w.workout_date = (p.r ->> 'workout_date')::date AND w.id <> p.id)
    ON CONFLICT (id) DO UPDATE SET
      workout_date = EXCLUDED.workout_date, memo = EXCLUDED.memo,
      updated_at = EXCLUDED.updated_at, deleted_at = EXCLUDED.deleted_at
    WHERE t.user_id = EXCLUDED.user_id AND t.updated_at < EXCLUDED.updated_at
    RETURNING t.id)
  UPDATE pg_temp.workout_push p SET status = 'applied'
    FROM up WHERE p.tbl = 'workouts' AND p.status = 'candidate' AND p.id = up.id;

  WITH up AS (
    INSERT INTO public.workout_workout_exercises AS t
           (id, user_id, workout_id, exercise_id, position, created_at, updated_at, deleted_at)
    SELECT p.id, v_uid, lower(p.r ->> 'workout_id')::uuid, lower(p.r ->> 'exercise_id')::uuid,
           (p.r ->> 'position')::numeric::int,
           workout_private.parse_ts(p.r -> 'created_at'), p.updated_at, workout_private.parse_ts(p.r -> 'deleted_at')
      FROM pg_temp.workout_push p WHERE p.tbl = 'workout_exercises' AND p.status = 'candidate'
    ON CONFLICT (id) DO UPDATE SET
      workout_id = EXCLUDED.workout_id, exercise_id = EXCLUDED.exercise_id, position = EXCLUDED.position,
      updated_at = EXCLUDED.updated_at, deleted_at = EXCLUDED.deleted_at
    WHERE t.user_id = EXCLUDED.user_id AND t.updated_at < EXCLUDED.updated_at
    RETURNING t.id)
  UPDATE pg_temp.workout_push p SET status = 'applied'
    FROM up WHERE p.tbl = 'workout_exercises' AND p.status = 'candidate' AND p.id = up.id;

  WITH up AS (
    INSERT INTO public.workout_sets AS t
           (id, user_id, workout_exercise_id, position, weight_kg, reps, is_completed, created_at, updated_at, deleted_at)
    SELECT p.id, v_uid, lower(p.r ->> 'workout_exercise_id')::uuid, (p.r ->> 'position')::numeric::int,
           (p.r ->> 'weight_kg')::numeric, (p.r ->> 'reps')::numeric::int,
           COALESCE((p.r ->> 'is_completed')::boolean, false),
           workout_private.parse_ts(p.r -> 'created_at'), p.updated_at, workout_private.parse_ts(p.r -> 'deleted_at')
      FROM pg_temp.workout_push p WHERE p.tbl = 'sets' AND p.status = 'candidate'
    ON CONFLICT (id) DO UPDATE SET
      workout_exercise_id = EXCLUDED.workout_exercise_id, position = EXCLUDED.position,
      weight_kg = EXCLUDED.weight_kg, reps = EXCLUDED.reps, is_completed = EXCLUDED.is_completed,
      updated_at = EXCLUDED.updated_at, deleted_at = EXCLUDED.deleted_at
    WHERE t.user_id = EXCLUDED.user_id AND t.updated_at < EXCLUDED.updated_at
    RETURNING t.id)
  UPDATE pg_temp.workout_push p SET status = 'applied'
    FROM up WHERE p.tbl = 'sets' AND p.status = 'candidate' AND p.id = up.id;

  SELECT COALESCE(jsonb_agg(raw_id ORDER BY tord, ord) FILTER (WHERE status = 'applied'), '[]'::jsonb),
         COALESCE(jsonb_agg(raw_id ORDER BY tord, ord) FILTER (WHERE status IN ('ignored', 'candidate')), '[]'::jsonb),
         COALESCE(jsonb_agg(jsonb_build_object('table', tbl, 'id', raw_id, 'code', err ->> 'code', 'message', err ->> 'message')
                            ORDER BY tord, ord) FILTER (WHERE status = 'rejected'), '[]'::jsonb)
    INTO v_applied, v_ignored, v_rejected
    FROM pg_temp.workout_push;

  DROP TABLE IF EXISTS pg_temp.workout_push;
  RETURN jsonb_build_object('applied', v_applied, 'ignored', v_ignored, 'rejected', v_rejected);
END;
$$;

-- 5. RPC: pull (SECURITY INVOKER — 읽기만 하므로 RLS를 그대로 받는다. 한 문장 = 한 스냅샷)
CREATE FUNCTION public.workout_sync_pull(since bigint DEFAULT 0, lim int DEFAULT 500) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path = '' AS $$
DECLARE
  v_uid text := auth.user_id();
  v_result jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION '로그인이 필요해요' USING ERRCODE = '42501';
  END IF;
  IF since IS NULL OR since < 0 OR lim IS NULL OR lim < 1 OR lim > 500 THEN
    RAISE EXCEPTION '요청 값이 올바르지 않아요' USING ERRCODE = '22023', DETAIL = 'invalid_query';
  END IF;

  WITH c AS (
    (SELECT 'exercises' AS tbl, x.server_seq AS seq,
            jsonb_build_object('id', x.id, 'user_id', x.user_id, 'name', x.name, 'body_part', x.body_part,
              'record_type', x.record_type, 'is_hidden', x.is_hidden,
              'created_at', to_char(x.created_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
              'updated_at', to_char(x.updated_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
              'deleted_at', to_char(x.deleted_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
              'server_seq', x.server_seq) AS row
       FROM public.workout_exercises x
      WHERE (x.user_id = v_uid OR x.user_id IS NULL) AND x.server_seq > since
      ORDER BY x.server_seq LIMIT lim + 1)
    UNION ALL
    (SELECT 'workouts', x.server_seq,
            jsonb_build_object('id', x.id, 'user_id', x.user_id, 'workout_date', x.workout_date::text, 'memo', x.memo,
              'created_at', to_char(x.created_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
              'updated_at', to_char(x.updated_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
              'deleted_at', to_char(x.deleted_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
              'server_seq', x.server_seq)
       FROM public.workout_workouts x
      WHERE x.user_id = v_uid AND x.server_seq > since
      ORDER BY x.server_seq LIMIT lim + 1)
    UNION ALL
    (SELECT 'workout_exercises', x.server_seq,
            jsonb_build_object('id', x.id, 'user_id', x.user_id, 'workout_id', x.workout_id,
              'exercise_id', x.exercise_id, 'position', x.position,
              'created_at', to_char(x.created_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
              'updated_at', to_char(x.updated_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
              'deleted_at', to_char(x.deleted_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
              'server_seq', x.server_seq)
       FROM public.workout_workout_exercises x
      WHERE x.user_id = v_uid AND x.server_seq > since
      ORDER BY x.server_seq LIMIT lim + 1)
    UNION ALL
    (SELECT 'sets', x.server_seq,
            jsonb_build_object('id', x.id, 'user_id', x.user_id, 'workout_exercise_id', x.workout_exercise_id,
              'position', x.position, 'weight_kg', x.weight_kg::float8, 'reps', x.reps, 'is_completed', x.is_completed,
              'created_at', to_char(x.created_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
              'updated_at', to_char(x.updated_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
              'deleted_at', to_char(x.deleted_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
              'server_seq', x.server_seq)
       FROM public.workout_sets x
      WHERE x.user_id = v_uid AND x.server_seq > since
      ORDER BY x.server_seq LIMIT lim + 1)
  ),
  page AS (SELECT tbl, seq, row, row_number() OVER (ORDER BY seq) AS rn FROM c),
  kept AS (SELECT tbl, seq, row FROM page WHERE rn <= lim)
  SELECT jsonb_build_object(
           'changes', jsonb_build_object(
             'exercises',         COALESCE((SELECT jsonb_agg(row ORDER BY seq) FROM kept WHERE tbl = 'exercises'), '[]'::jsonb),
             'workouts',          COALESCE((SELECT jsonb_agg(row ORDER BY seq) FROM kept WHERE tbl = 'workouts'), '[]'::jsonb),
             'workout_exercises', COALESCE((SELECT jsonb_agg(row ORDER BY seq) FROM kept WHERE tbl = 'workout_exercises'), '[]'::jsonb),
             'sets',              COALESCE((SELECT jsonb_agg(row ORDER BY seq) FROM kept WHERE tbl = 'sets'), '[]'::jsonb)),
           'next_cursor', COALESCE((SELECT max(seq) FROM kept), since),
           'has_more', (SELECT count(*) FROM page) > lim)
    INTO v_result;
  RETURN v_result;
END;
$$;

-- 6. RPC: 계정 삭제 (SECURITY DEFINER — neon_auth 스키마는 neondb_owner만 지울 수 있다)
--    새 앱이 생기면 그 앱의 마이그레이션에서 CREATE OR REPLACE로 그 앱 테이블 DELETE를 추가한다.
CREATE FUNCTION public.delete_my_account() RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_uid text := auth.user_id();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION '로그인이 필요해요' USING ERRCODE = '42501';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(v_uid, 0));
  DELETE FROM public.workout_sets              WHERE user_id = v_uid;
  DELETE FROM public.workout_workout_exercises WHERE user_id = v_uid;
  DELETE FROM public.workout_workouts          WHERE user_id = v_uid;
  DELETE FROM public.workout_exercises         WHERE user_id = v_uid;
  DELETE FROM neon_auth."user" WHERE id = v_uid::uuid;  -- session·account는 CASCADE
  RETURN jsonb_build_object('deleted', true);
END;
$$;

REVOKE ALL ON FUNCTION public.workout_sync_push(jsonb)     FROM PUBLIC, anonymous;
REVOKE ALL ON FUNCTION public.workout_sync_pull(bigint, int) FROM PUBLIC, anonymous;
REVOKE ALL ON FUNCTION public.delete_my_account()          FROM PUBLIC, anonymous;
GRANT EXECUTE ON FUNCTION public.workout_sync_push(jsonb)     TO authenticated;
GRANT EXECUTE ON FUNCTION public.workout_sync_pull(bigint, int) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_my_account()          TO authenticated;
