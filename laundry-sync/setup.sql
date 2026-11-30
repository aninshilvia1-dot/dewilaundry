-- Jalankan sekali pada Supabase SQL Editor. Buat akun di Authentication dahulu,
-- lalu tambahkan profil Owner/Karyawan memakai bagian seed di README.md.
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null,
  role text not null check (role in ('owner','staff')),
  branch_id text,
  branch_name text,
  created_at timestamptz not null default now()
);

create table if not exists public.laundry_records (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('order','expense','close')),
  receipt_no text,
  branch_id text not null,
  branch_name text,
  customer_name text,
  phone text,
  category text,
  service_name text,
  quantity numeric(12,3),
  unit_price numeric(14,2),
  total numeric(14,2) not null default 0,
  paid numeric(14,2) not null default 0,
  paid_cash numeric(14,2) not null default 0,
  paid_qris numeric(14,2) not null default 0,
  change_amount numeric(14,2) not null default 0,
  last_payment_method text,
  payment_proof_path text,
  discount numeric(14,2) not null default 0,
  extra numeric(14,2) not null default 0,
  hpp numeric(14,2) not null default 0,
  amount numeric(14,2),
  drawer_amount numeric(14,2),
  cash_difference numeric(14,2),
  business_line text,
  due_date date,
  service_date date not null default current_date,
  process_status text,
  pickup_status text,
  payment_status text,
  voided boolean not null default false,
  note text,
  created_by uuid not null default auth.uid() references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.laundry_day_closures (
  branch_id text not null,
  service_date date not null,
  closed_by uuid not null references auth.users(id),
  drawer_amount numeric(14,2) not null,
  cash_difference numeric(14,2) not null,
  closed_at timestamptz not null default now(),
  primary key (branch_id, service_date)
);

create table if not exists public.laundry_receipt_sequences (
  branch_id text primary key,
  last_number bigint not null default 0
);

create table if not exists public.laundry_audit_log (
  id bigint generated always as identity primary key,
  record_id uuid not null,
  action text not null,
  actor uuid,
  changed_at timestamptz not null default now(),
  before_data jsonb,
  after_data jsonb
);

create or replace function public.current_laundry_role()
returns text language sql stable security definer set search_path = public
as $$ select role from public.profiles where id = auth.uid() $$;
create or replace function public.current_laundry_branch()
returns text language sql stable security definer set search_path = public
as $$ select branch_id from public.profiles where id = auth.uid() $$;

alter table public.profiles enable row level security;
alter table public.laundry_records enable row level security;
alter table public.laundry_day_closures enable row level security;
alter table public.laundry_audit_log enable row level security;
alter table public.laundry_receipt_sequences enable row level security;

drop policy if exists "profile read self or owner" on public.profiles;
create policy "profile read self or owner" on public.profiles for select to authenticated
using (id = auth.uid() or public.current_laundry_role() = 'owner');

drop policy if exists "records read by role" on public.laundry_records;
create policy "records read by role" on public.laundry_records for select to authenticated
using (public.current_laundry_role() = 'owner' or branch_id = public.current_laundry_branch());

drop policy if exists "records insert by role" on public.laundry_records;
create policy "records insert by role" on public.laundry_records for insert to authenticated
with check (
  (public.current_laundry_role() = 'owner' or branch_id = public.current_laundry_branch())
  and not exists (select 1 from public.laundry_day_closures c where c.branch_id = laundry_records.branch_id and c.service_date = laundry_records.service_date)
);

drop policy if exists "records update open branch" on public.laundry_records;
create policy "records update open branch" on public.laundry_records for update to authenticated
using (
 (public.current_laundry_role() = 'owner' or branch_id = public.current_laundry_branch())
 and not exists (select 1 from public.laundry_day_closures c where c.branch_id = laundry_records.branch_id and c.service_date = laundry_records.service_date)
)
with check (
 (public.current_laundry_role() = 'owner' or branch_id = public.current_laundry_branch())
 and (public.current_laundry_role() = 'owner' or not exists (
   select 1 from public.laundry_day_closures c where c.branch_id = laundry_records.branch_id and c.service_date = laundry_records.service_date
 ))
);

drop policy if exists "closures read by role" on public.laundry_day_closures;
create policy "closures read by role" on public.laundry_day_closures for select to authenticated
using (public.current_laundry_role() = 'owner' or branch_id = public.current_laundry_branch());
drop policy if exists "audit read owner" on public.laundry_audit_log;
create policy "audit read owner" on public.laundry_audit_log for select to authenticated
using (public.current_laundry_role() = 'owner');

create or replace function public.next_receipt_number(p_branch text)
returns text language plpgsql security definer set search_path = public
as $$
declare n bigint; prefix text;
begin
  if auth.uid() is null then raise exception 'Login diperlukan'; end if;
  if public.current_laundry_role() <> 'owner' and p_branch <> public.current_laundry_branch() then
    raise exception 'Cabang tidak sesuai dengan akun';
  end if;
  insert into public.laundry_receipt_sequences(branch_id,last_number) values (p_branch,1)
  on conflict (branch_id) do update set last_number=public.laundry_receipt_sequences.last_number+1
  returning last_number into n;
  prefix := upper(regexp_replace(coalesce(p_branch,'BB'),'[^A-Za-z0-9]','','g'));
  return left(prefix,1)||'-'||lpad(n::text,4,'0');
end; $$;

create or replace function public.close_laundry_day(p_branch text,p_date date,p_drawer numeric,p_difference numeric)
returns void language plpgsql security definer set search_path = public
as $$
begin
  if auth.uid() is null then raise exception 'Login diperlukan'; end if;
  if public.current_laundry_role() <> 'owner' and p_branch <> public.current_laundry_branch() then
    raise exception 'Cabang tidak sesuai dengan akun';
  end if;
  insert into public.laundry_records(kind,branch_id,branch_name,service_date,amount,drawer_amount,cash_difference,note,created_by)
  values('close',p_branch,p_branch,p_date,0,p_drawer,p_difference,'Tutup kas harian',auth.uid());
  insert into public.laundry_day_closures(branch_id,service_date,closed_by,drawer_amount,cash_difference)
  values(p_branch,p_date,auth.uid(),p_drawer,p_difference);
end; $$;

create or replace function public.audit_laundry_record()
returns trigger language plpgsql security definer set search_path = public
as $$
begin
  if tg_op = 'UPDATE' then
    new.updated_at := now();
    insert into public.laundry_audit_log(record_id,action,actor,before_data,after_data)
    values(old.id,'update',auth.uid(),to_jsonb(old),to_jsonb(new));
    return new;
  elsif tg_op = 'INSERT' then
    insert into public.laundry_audit_log(record_id,action,actor,after_data)
    values(new.id,'insert',auth.uid(),to_jsonb(new));
    return new;
  end if;
  return old;
end; $$;
drop trigger if exists laundry_record_audit on public.laundry_records;
create trigger laundry_record_audit before insert or update on public.laundry_records
for each row execute function public.audit_laundry_record();

grant usage on schema public to authenticated;
grant select on public.profiles, public.laundry_records, public.laundry_day_closures to authenticated;
grant insert, update on public.laundry_records to authenticated;
grant select on public.laundry_audit_log to authenticated;
grant execute on function public.next_receipt_number(text) to authenticated;
grant execute on function public.close_laundry_day(text,date,numeric,numeric) to authenticated;

-- Bukti QRIS disimpan dalam bucket privat dengan folder per cabang.
insert into storage.buckets (id,name,public)
values ('laundry-payment-proofs','laundry-payment-proofs',false)
on conflict (id) do update set public=false;

drop policy if exists "payment proofs read by branch" on storage.objects;
create policy "payment proofs read by branch" on storage.objects for select to authenticated
using (
  bucket_id = 'laundry-payment-proofs'
  and (public.current_laundry_role() = 'owner' or (storage.foldername(name))[1] = public.current_laundry_branch())
);
drop policy if exists "payment proofs add by branch" on storage.objects;
create policy "payment proofs add by branch" on storage.objects for insert to authenticated
with check (
  bucket_id = 'laundry-payment-proofs'
  and (public.current_laundry_role() = 'owner' or (storage.foldername(name))[1] = public.current_laundry_branch())
);

-- Realtime: aktifkan laundry_records melalui Database > Replication di dashboard
-- Supabase, atau jalankan: alter publication supabase_realtime add table public.laundry_records;

-- Add Owner dashboard master data and reporting support.
-- Safe to run after setup.sql; statements are repeatable.

alter table public.profiles add column if not exists is_active boolean not null default true;
alter table public.laundry_records add column if not exists void_status text;
alter table public.laundry_records add column if not exists void_reason text;
alter table public.laundry_records add column if not exists paid_transfer numeric(14,2) not null default 0;

create table if not exists public.laundry_branches (
  id text primary key,
  name text not null,
  address text,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.laundry_services (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  category text not null,
  unit text not null default 'kg',
  price numeric(14,2) not null default 0,
  hpp numeric(14,2) not null default 0,
  custom boolean not null default false,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
create unique index if not exists laundry_services_category_name_uidx on public.laundry_services(category,name);

create table if not exists public.laundry_fixed_costs (
  id uuid primary key default gen_random_uuid(),
  billing_month date not null,
  branch_id text,
  branch_name text,
  category text not null,
  amount numeric(14,2) not null check (amount > 0),
  note text,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.laundry_opening_balances (
  id boolean primary key default true check (id),
  opening_cash numeric(14,2) not null default 0,
  opening_bank numeric(14,2) not null default 0,
  fixed_assets numeric(14,2) not null default 0,
  liabilities numeric(14,2) not null default 0,
  paid_in_capital numeric(14,2) not null default 0,
  updated_by uuid references auth.users(id),
  updated_at timestamptz not null default now()
);

insert into public.laundry_branches(id,name,is_active) values
 ('dewi-kemantren-3','Dewi Laundry - Kemantren 3',true),
 ('dewi-kemantren-2-rt4','Dewi Laundry - Kemantren II RT 4/RW 3',true),
 ('dewi-kemantren-1-rt11','Dewi Laundry - Kemantren I RT 11/RW 3',true),
 ('dewi-budi-utomo','Dewi Laundry - Budi Utomo',true)
on conflict (id) do nothing;

insert into public.laundry_branches(id,name,is_active)
select branch_id,coalesce(max(branch_name),branch_id),true from public.profiles
where branch_id is not null and branch_id<>'' group by branch_id
on conflict (id) do nothing;

insert into public.laundry_services(name,category,unit,price,hpp,custom) values
 ('Cuci kering dan setrika - Reguler (3 hari)','Kiloan','kg',6000,0,false),
 ('Cuci kering dan setrika - Express (2 hari)','Kiloan','kg',7000,0,false),
 ('Cuci kering dan setrika - Kilat (12 jam-1 hari)','Kiloan','kg',9000,0,false),
 ('CK - 3 Days','Kiloan','kg',4000,0,false),
 ('CK - 2 Days','Kiloan','kg',5000,0,false),
 ('CK - 1 Day','Kiloan','kg',6000,0,false),
 ('JS - 3 Days','Kiloan','kg',4000,0,false),
 ('JS - 2 Days','Kiloan','kg',5000,0,false),
 ('JS - 1 Day','Kiloan','kg',6000,0,false),
 ('Cuci basah - Custom','Kiloan','kg',0,0,true),
 ('Karpet - Custom','Karpet','m2',0,0,true),
 ('Kasur - Custom','Kasur','unit',0,0,true),
 ('Wenter - Custom','Wenter','unit',0,0,true)
on conflict (category,name) do nothing;

alter table public.laundry_branches enable row level security;
alter table public.laundry_services enable row level security;
alter table public.laundry_fixed_costs enable row level security;
alter table public.laundry_opening_balances enable row level security;

drop policy if exists "branches read authenticated" on public.laundry_branches;
create policy "branches read authenticated" on public.laundry_branches for select to authenticated
using (public.current_laundry_role()='owner' or id=public.current_laundry_branch());
drop policy if exists "branches manage owner" on public.laundry_branches;
create policy "branches manage owner" on public.laundry_branches for all to authenticated
using (public.current_laundry_role()='owner') with check (public.current_laundry_role()='owner');

drop policy if exists "services read authenticated" on public.laundry_services;
create policy "services read authenticated" on public.laundry_services for select to authenticated
using (public.current_laundry_role()='owner');
drop policy if exists "services manage owner" on public.laundry_services;
create policy "services manage owner" on public.laundry_services for all to authenticated
using (public.current_laundry_role()='owner') with check (public.current_laundry_role()='owner');

-- Kasir needs service prices but must not be able to read the Owner's HPP.
create or replace view public.laundry_service_menu as
select id,name,category,unit,price,custom,is_active,created_at from public.laundry_services;
grant select on public.laundry_service_menu to authenticated;

create or replace function public.calculate_laundry_order_hpp()
returns trigger language plpgsql security definer set search_path = public
as $$
declare standard_hpp numeric;
begin
  if new.kind='order' and coalesce(new.hpp,0)=0 and new.service_name is not null then
    select s.hpp into standard_hpp from public.laundry_services s
    where s.category=new.category and s.name=new.service_name and s.custom=false and s.is_active=true limit 1;
    if found then new.hpp:=standard_hpp*coalesce(new.quantity,0); end if;
  end if;
  return new;
end; $$;
drop trigger if exists laundry_record_00_hpp on public.laundry_records;
create trigger laundry_record_00_hpp before insert on public.laundry_records
for each row execute function public.calculate_laundry_order_hpp();

drop policy if exists "fixed costs owner all" on public.laundry_fixed_costs;
create policy "fixed costs owner all" on public.laundry_fixed_costs for all to authenticated
using (public.current_laundry_role()='owner') with check (public.current_laundry_role()='owner');
drop policy if exists "opening balance owner all" on public.laundry_opening_balances;
create policy "opening balance owner all" on public.laundry_opening_balances for all to authenticated
using (public.current_laundry_role()='owner') with check (public.current_laundry_role()='owner');
drop policy if exists "profiles update owner" on public.profiles;
create policy "profiles update owner" on public.profiles for update to authenticated
using (public.current_laundry_role()='owner') with check (public.current_laundry_role()='owner');

grant select,insert,update,delete on public.laundry_branches,public.laundry_services,public.laundry_fixed_costs,public.laundry_opening_balances to authenticated;
grant update on public.profiles to authenticated;

do $$ begin
  alter publication supabase_realtime add table public.laundry_branches;
exception when duplicate_object then null; when undefined_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table public.laundry_services;
exception when duplicate_object then null; when undefined_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table public.laundry_fixed_costs;
exception when duplicate_object then null; when undefined_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table public.laundry_opening_balances;
exception when duplicate_object then null; when undefined_object then null; end $$;
