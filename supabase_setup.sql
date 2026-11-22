-- حامل الراية: إعداد قاعدة البيانات Supabase
-- نفّذ كامل هذا الملف مرة واحدة من Supabase > SQL Editor.

create extension if not exists pgcrypto with schema extensions;

create table if not exists public.raya_participants (
  id uuid primary key default gen_random_uuid(),
  student_id text not null unique,
  full_name text not null,
  group_name text not null default '',
  avatar text not null default '🥷',
  access_token uuid not null default gen_random_uuid(),
  total_score integer not null default 0,
  solved jsonb not null default '{}'::jsonb,
  solved_at jsonb not null default '{}'::jsonb,
  lab_progress jsonb not null default '{}'::jsonb,
  registered_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.raya_admin_users (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

alter table public.raya_participants enable row level security;
alter table public.raya_admin_users enable row level security;

create or replace function public.raya_is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.raya_admin_users
    where user_id = auth.uid()
  );
$$;

revoke all on function public.raya_is_admin() from public;
grant execute on function public.raya_is_admin() to authenticated;

-- لا يستطيع الزوار قراءة بيانات المشاركين. المشرفون المعتمدون فقط يمكنهم ذلك.
drop policy if exists "Admins can read participants" on public.raya_participants;
create policy "Admins can read participants"
on public.raya_participants for select
to authenticated
using (public.raya_is_admin());

drop policy if exists "Admins can read their admin record" on public.raya_admin_users;
create policy "Admins can read their admin record"
on public.raya_admin_users for select
to authenticated
using (user_id = auth.uid());

revoke all on public.raya_participants from anon, authenticated;
grant select on public.raya_participants to authenticated;
revoke all on public.raya_admin_users from anon, authenticated;
grant select on public.raya_admin_users to authenticated;

-- تسجيل عام: الرقم الجامعي فريد على مستوى قاعدة البيانات.
create or replace function public.raya_register_participant(
  p_full_name text,
  p_student_id text,
  p_group_name text default '',
  p_avatar text default '🥷'
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  new_row public.raya_participants;
begin
  if length(trim(coalesce(p_full_name, ''))) < 2
     or length(trim(coalesce(p_student_id, ''))) = 0 then
    raise exception 'INVALID_REGISTRATION';
  end if;

  insert into public.raya_participants(full_name, student_id, group_name, avatar)
  values (left(trim(p_full_name), 80), left(trim(p_student_id), 40),
          left(trim(coalesce(p_group_name, '')), 40), left(coalesce(p_avatar, '🥷'), 12))
  returning * into new_row;

  return jsonb_build_object(
    'token', new_row.access_token::text,
    'participant', jsonb_build_object(
      'student_id', new_row.student_id,
      'full_name', new_row.full_name,
      'group_name', new_row.group_name,
      'avatar', new_row.avatar
    )
  );
exception
  when unique_violation then
    raise exception 'ALREADY_REGISTERED' using errcode = 'P0001';
end;
$$;

-- استعادة بيانات المتسابق على جهازه باستخدام رمز خاص به.
create or replace function public.raya_get_my_participant(
  p_student_id text,
  p_access_token text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  r public.raya_participants;
begin
  select * into r from public.raya_participants
  where student_id = trim(p_student_id)
    and access_token = p_access_token::uuid;
  if not found then return null; end if;
  return jsonb_build_object(
    'student_id', r.student_id,
    'full_name', r.full_name,
    'group_name', r.group_name,
    'avatar', r.avatar,
    'total_score', r.total_score,
    'solved', r.solved,
    'solved_at', r.solved_at,
    'lab_progress', r.lab_progress
  );
end;
$$;

-- حفظ تقدم المتسابق فقط عند تقديم رمز الوصول الخاص به.
create or replace function public.raya_save_progress(
  p_student_id text,
  p_access_token text,
  p_total_score integer,
  p_solved jsonb,
  p_solved_at jsonb,
  p_lab_progress jsonb
)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  affected integer;
begin
  update public.raya_participants
  set total_score = greatest(0, least(coalesce(p_total_score, 0), 100000)),
      solved = coalesce(p_solved, '{}'::jsonb),
      solved_at = coalesce(p_solved_at, '{}'::jsonb),
      lab_progress = coalesce(p_lab_progress, '{}'::jsonb),
      updated_at = now()
  where student_id = trim(p_student_id)
    and access_token = p_access_token::uuid;
  get diagnostics affected = row_count;
  return affected = 1;
end;
$$;

revoke all on function public.raya_register_participant(text,text,text,text) from public;
revoke all on function public.raya_get_my_participant(text,text) from public;
revoke all on function public.raya_save_progress(text,text,integer,jsonb,jsonb,jsonb) from public;
grant execute on function public.raya_register_participant(text,text,text,text) to anon, authenticated;
grant execute on function public.raya_get_my_participant(text,text) to anon, authenticated;
grant execute on function public.raya_save_progress(text,text,integer,jsonb,jsonb,jsonb) to anon, authenticated;

-- بعد إنشاء حساب المشرف من Authentication > Users، أضف UUID الخاص به هنا:
-- insert into public.raya_admin_users(user_id) values ('PUT-AUTH-USER-UUID-HERE');
