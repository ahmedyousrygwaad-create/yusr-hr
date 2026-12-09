create extension if not exists pgcrypto;
create table if not exists public.workspaces(id uuid primary key default gen_random_uuid(),name text not null default 'شركة مصر البهية',data jsonb not null default '{}'::jsonb,rev bigint not null default 1,updated_at timestamptz not null default now(),updated_by uuid);
create table if not exists public.members(user_id uuid primary key references auth.users(id) on delete cascade,workspace_id uuid not null references public.workspaces(id) on delete cascade,email text not null,name text,role text not null default 'member',created_at timestamptz not null default now());
alter table public.workspaces enable row level security;
alter table public.members enable row level security;
create or replace function public.current_workspace() returns uuid language sql stable security definer set search_path=public as $$select workspace_id from public.members where user_id=auth.uid() limit 1$$;
create or replace function public.claim_workspace() returns jsonb language plpgsql security definer set search_path=public as $$
declare v_ws uuid; v_role text; v_email text; v_uid uuid:=auth.uid();
begin
 if v_uid is null then raise exception 'no_auth'; end if;
 select workspace_id,role into v_ws,v_role from public.members where user_id=v_uid;
 if v_ws is not null then return jsonb_build_object('workspace_id',v_ws,'role',v_role); end if;
 select email into v_email from auth.users where id=v_uid;
 select id into v_ws from public.workspaces order by created_at limit 1;
 if v_ws is null then insert into public.workspaces(name) values('شركة مصر البهية') returning id into v_ws; end if;
 v_role:=case when (select count(*) from public.members)=0 then 'admin' else 'member' end;
 insert into public.members(user_id,workspace_id,email,role) values(v_uid,v_ws,coalesce(v_email,''),v_role);
 return jsonb_build_object('workspace_id',v_ws,'role',v_role);
end $$;
create or replace function public.save_workspace(p_data jsonb,p_base_rev bigint) returns jsonb language plpgsql security definer set search_path=public as $$
declare v_ws uuid; v_rev bigint; v_up timestamptz;
begin
 v_ws:=public.current_workspace();
 if v_ws is null then raise exception 'no_workspace'; end if;
 update public.workspaces set data=p_data,rev=rev+1,updated_at=now(),updated_by=auth.uid() where id=v_ws and rev=p_base_rev returning rev,updated_at into v_rev,v_up;
 if v_rev is null then
  select rev,updated_at into v_rev,v_up from public.workspaces where id=v_ws;
  return jsonb_build_object('ok',false,'conflict',true,'rev',v_rev,'updated_at',v_up);
 end if;
 return jsonb_build_object('ok',true,'rev',v_rev,'updated_at',v_up);
end $$;
create or replace function public.admin_create_user(p_email text,p_password text,p_name text default null) returns jsonb language plpgsql security definer set search_path=public,extensions as $$
declare v_ws uuid; v_role text; v_uid uuid:=gen_random_uuid(); v_email text:=lower(btrim(coalesce(p_email,'')));
begin
 select workspace_id,role into v_ws,v_role from public.members where user_id=auth.uid();
 if v_ws is null or v_role<>'admin' then raise exception 'غير مصرح'; end if;
 if v_email='' or length(coalesce(p_password,''))<6 then raise exception 'بيانات غير مكتملة'; end if;
 if exists(select 1 from public.members where lower(email)=v_email) then raise exception 'البريد مستخدم بالفعل'; end if;
 if exists(select 1 from auth.users where lower(email)=v_email) then raise exception 'البريد مستخدم بالفعل'; end if;
 insert into auth.users(instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at,raw_app_meta_data,raw_user_meta_data,confirmation_token,recovery_token,email_change_token_new,email_change)
 values('00000000-0000-0000-0000-000000000000',v_uid,'authenticated','authenticated',v_email,crypt(p_password,gen_salt('bf')),now(),now(),now(),'{"provider":"email","providers":["email"]}'::jsonb,jsonb_build_object('name',p_name),'','','','');
 if exists(select 1 from information_schema.columns where table_schema='auth' and table_name='identities' and column_name='provider_id') then
insert into auth.identities(id,provider_id,user_id,identity_data,provider,last_sign_in_at,created_at,updated_at) values(gen_random_uuid(),v_uid::text,v_uid,jsonb_build_object('sub',v_uid::text,'email',v_email,'email_verified',true),'email',now(),now(),now());
 else
  insert into auth.identities(id,user_id,identity_data,provider,last_sign_in_at,created_at,updated_at) values(v_uid::text,v_uid,jsonb_build_object('sub',v_uid::text,'email',v_email,'email_verified',true),'email',now(),now(),now());
 end if;
 insert into public.members(user_id,workspace_id,email,name,role) values(v_uid,v_ws,v_email,p_name,'member');
 return jsonb_build_object('ok',true,'user_id',v_uid);
end $$;
drop policy if exists ws_select on public.workspaces;
create policy ws_select on public.workspaces for select to authenticated using(id=public.current_workspace());
drop policy if exists ws_update on public.workspaces;
create policy ws_update on public.workspaces for update to authenticated using(id=public.current_workspace()) with check(id=public.current_workspace());
drop policy if exists mem_select on public.members;
create policy mem_select on public.members for select to authenticated using(workspace_id=public.current_workspace());
grant usage on schema public to authenticated;
grant select,update on public.workspaces to authenticated;
grant select on public.members to authenticated;
grant execute on function public.save_workspace(jsonb,bigint),public.claim_workspace(),public.admin_create_user(text,text,text),public.current_workspace() to authenticated;
