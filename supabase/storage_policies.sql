-- CampusPool — Supabase Storage setup (free tier).
-- Run once in Supabase Dashboard > SQL Editor AFTER enabling
-- Authentication > Sign In / Providers > Third-Party Auth > Firebase
-- with your Firebase project ID.
--
-- Replace every campuspool-5820 below with your Firebase project ID.
--
-- Model: users sign in with Firebase only. The app sends the Firebase ID
-- token to Supabase (supabase_flutter `accessToken`), and these policies
-- trust it only if it was issued for *our* Firebase project and the email is
-- verified. Each user can upload/read only under `{firebaseUid}/…`;
-- CampusPool admins (listed in public.campuspool_admins) can read all.
-- Nothing in the bucket is public; reviewers get 5-minute signed URLs.

-- 1. Private bucket (5 MB per image, images only).
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('verification-docs', 'verification-docs', false, 5242880,
        array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update
  set public = false,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- 2. Admin allow-list (Firebase UIDs). No RLS policies → not readable via API.
create table if not exists public.campuspool_admins (
  firebase_uid text primary key,
  note text,
  created_at timestamptz default now()
);
alter table public.campuspool_admins enable row level security;

-- 3. Helpers.
create or replace function public.cp_is_firebase_user()
returns boolean
language sql stable
as $$
  select coalesce(auth.jwt() ->> 'iss', '') = 'https://securetoken.google.com/campuspool-5820'
     and coalesce(auth.jwt() ->> 'aud', '') = 'campuspool-5820'
     and coalesce((auth.jwt() ->> 'email_verified')::boolean, false);
$$;

create or replace function public.cp_is_admin()
returns boolean
language sql stable security definer
set search_path = public
as $$
  select public.cp_is_firebase_user()
     and exists (select 1 from public.campuspool_admins
                 where firebase_uid = auth.jwt() ->> 'sub');
$$;

-- 4. Policies. Firebase tokens carry no Supabase `role` claim, so requests
--    run as `anon`; the JWT checks above are what grant access.
drop policy if exists "cp owner upload" on storage.objects;
create policy "cp owner upload" on storage.objects
  for insert to anon, authenticated
  with check (
    bucket_id = 'verification-docs'
    and public.cp_is_firebase_user()
    and (storage.foldername(name))[1] = auth.jwt() ->> 'sub'
  );

drop policy if exists "cp owner or admin read" on storage.objects;
create policy "cp owner or admin read" on storage.objects
  for select to anon, authenticated
  using (
    bucket_id = 'verification-docs'
    and public.cp_is_firebase_user()
    and ((storage.foldername(name))[1] = auth.jwt() ->> 'sub' or public.cp_is_admin())
  );

drop policy if exists "cp admin delete" on storage.objects;
create policy "cp admin delete" on storage.objects
  for delete to anon, authenticated
  using (bucket_id = 'verification-docs' and public.cp_is_admin());

-- 5. Register yourself as an admin (your Firebase Auth UID from the
--    Firebase console > Authentication > Users):
-- insert into public.campuspool_admins (firebase_uid, note) values ('YOUR_FIREBASE_UID', 'me');
