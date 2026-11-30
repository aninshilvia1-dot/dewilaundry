-- Jalankan pada project Supabase yang sudah memakai setup.sql sebelumnya.
-- Menambah nilai kembalian, metode pembayaran terakhir, dan bukti foto QRIS privat.
alter table public.laundry_records
  add column if not exists change_amount numeric(14,2) not null default 0,
  add column if not exists last_payment_method text,
  add column if not exists payment_proof_path text;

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
