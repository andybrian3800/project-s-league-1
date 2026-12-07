-- 2026 Fall MES S-League 최고의 명장면 투표
-- Supabase → SQL Editor → 이 파일 전체 붙여넣고 Run (한 번만)
--
-- 표는 아래 함수로만 들어간다. 테이블엔 정책이 없어서 직접 읽기·쓰기 불가.
-- 규칙: 학번 10자리, 1인 1회 제출, 서로 다른 장면 1~3개, 마감 2026-12-16 23:59:59 KST

create table if not exists public.best_ballots (
  sid        text primary key,
  name       text not null,
  clips      int[] not null,
  created_at timestamptz not null default now()
);
alter table public.best_ballots enable row level security;

create or replace function public.best_vote(p_sid text, p_name text, p_clips int[])
returns void language plpgsql security definer set search_path = public as $$
begin
  if now() > timestamptz '2026-12-16 23:59:59+09' then
    raise exception '투표가 마감되었습니다';
  end if;
  if p_sid !~ '^\d{10}$' then raise exception '학번은 숫자 10자리입니다'; end if;
  p_name := btrim(p_name);
  if length(p_name) not between 2 and 20 then raise exception '이름을 확인하세요'; end if;
  if cardinality(p_clips) not between 1 and 3
     or (select count(distinct c) from unnest(p_clips) c) <> cardinality(p_clips)
     or exists (select 1 from unnest(p_clips) c where c not between 1 and 8) then
    raise exception '서로 다른 장면을 1~3개 선택하세요';
  end if;
  insert into best_ballots (sid, name, clips) values (p_sid, p_name, p_clips);
exception when unique_violation then
  raise exception '이미 투표한 학번입니다';
end $$;

create or replace function public.best_voted(p_sid text)
returns boolean language sql security definer set search_path = public as $$
  select exists (select 1 from best_ballots where sid = p_sid)
$$;

drop function if exists public.best_results();
-- 결과는 관리자(남윤종)만 조회
create or replace function public.best_results(p_sid text, p_name text)
returns json language plpgsql security definer set search_path = public as $$
begin
  if p_sid is distinct from '2022314458' or btrim(p_name) is distinct from '남윤종' then
    raise exception '권한이 없습니다';
  end if;
  return json_build_object(
    'voters', (select count(*) from best_ballots),
    'counts', coalesce((select json_object_agg(c, n) from
                (select c, count(*) n from best_ballots, unnest(clips) c group by c) t), '{}'::json));
end $$;

revoke all on public.best_ballots from anon, authenticated;
grant execute on function public.best_vote(text, text, int[]), public.best_voted(text), public.best_results(text, text)
  to anon, authenticated;

-- 시상 전 확인용 (SQL Editor에서 실행): 누가 무엇에 투표했는지
--   select sid, name, clips, created_at from best_ballots order by created_at;
-- 장난 표 삭제:
--   delete from best_ballots where sid = '2026xxxxxx';
