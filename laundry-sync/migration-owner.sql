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
