-- Privacidade no financeiro: lançamentos de categorias privadas (Distribuição de Lucros)
-- só aparecem para quem tem a permissão financeiro.lucros.ver. O bloqueio é no banco (RLS),
-- não só na tela. O cálculo de saldo continua contando tudo, porque as funções de
-- recálculo são SECURITY DEFINER e rodam como dono das tabelas.

alter table public.expense_categories
  add column if not exists is_private boolean not null default false;

update public.expense_categories set is_private = true where name = 'Distribuição de Lucros';

create or replace function public.current_user_can(_key text)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select exists (
    select 1 from public.get_user_permissions(auth.uid()) p
    where p.permission_key = _key and p.resource_id is null
  );
$$;

create or replace function public.private_expense_category_ids()
returns uuid[]
language sql stable security definer
set search_path = public
as $$
  select coalesce(array_agg(id), '{}'::uuid[]) from public.expense_categories where is_private;
$$;

create or replace function public.private_payable_ids()
returns uuid[]
language sql stable security definer
set search_path = public
as $$
  select coalesce(array_agg(ap.id), '{}'::uuid[])
  from public.accounts_payable ap
  join public.expense_categories c on c.id = ap.category_id
  where c.is_private;
$$;

revoke all on function public.current_user_can(text) from public, anon;
revoke all on function public.private_expense_category_ids() from public, anon;
revoke all on function public.private_payable_ids() from public, anon;
grant execute on function public.current_user_can(text) to authenticated;
grant execute on function public.private_expense_category_ids() to authenticated;
grant execute on function public.private_payable_ids() to authenticated;

-- expense_categories
drop policy if exists "Authenticated users can view all expense categories" on public.expense_categories;
drop policy if exists "Authenticated users can update expense categories" on public.expense_categories;
drop policy if exists "Authenticated users can delete expense categories" on public.expense_categories;
drop policy if exists "Authenticated users can create expense categories" on public.expense_categories;

create policy "Ver categorias (privadas exigem financeiro.lucros.ver)" on public.expense_categories
  for select to authenticated
  using (not is_private or (select public.current_user_can('financeiro.lucros.ver')));
create policy "Criar categorias (privadas exigem financeiro.lucros.ver)" on public.expense_categories
  for insert to authenticated
  with check (not is_private or (select public.current_user_can('financeiro.lucros.ver')));
create policy "Editar categorias (privadas exigem financeiro.lucros.ver)" on public.expense_categories
  for update to authenticated
  using (not is_private or (select public.current_user_can('financeiro.lucros.ver')))
  with check (not is_private or (select public.current_user_can('financeiro.lucros.ver')));
create policy "Excluir categorias (privadas exigem financeiro.lucros.ver)" on public.expense_categories
  for delete to authenticated
  using (not is_private or (select public.current_user_can('financeiro.lucros.ver')));

-- accounts_payable
drop policy if exists "Authenticated users can view all accounts payable" on public.accounts_payable;
drop policy if exists "Authenticated users can update accounts payable" on public.accounts_payable;
drop policy if exists "Authenticated users can delete accounts payable" on public.accounts_payable;
drop policy if exists "Authenticated users can create accounts payable" on public.accounts_payable;

create policy "Ver contas a pagar (privadas exigem financeiro.lucros.ver)" on public.accounts_payable
  for select to authenticated
  using (not coalesce(category_id = any ((select public.private_expense_category_ids())::uuid[]), false)
         or (select public.current_user_can('financeiro.lucros.ver')));
create policy "Criar contas a pagar (privadas exigem financeiro.lucros.ver)" on public.accounts_payable
  for insert to authenticated
  with check (not coalesce(category_id = any ((select public.private_expense_category_ids())::uuid[]), false)
              or (select public.current_user_can('financeiro.lucros.ver')));
create policy "Editar contas a pagar (privadas exigem financeiro.lucros.ver)" on public.accounts_payable
  for update to authenticated
  using (not coalesce(category_id = any ((select public.private_expense_category_ids())::uuid[]), false)
         or (select public.current_user_can('financeiro.lucros.ver')))
  with check (not coalesce(category_id = any ((select public.private_expense_category_ids())::uuid[]), false)
              or (select public.current_user_can('financeiro.lucros.ver')));
create policy "Excluir contas a pagar (privadas exigem financeiro.lucros.ver)" on public.accounts_payable
  for delete to authenticated
  using (not coalesce(category_id = any ((select public.private_expense_category_ids())::uuid[]), false)
         or (select public.current_user_can('financeiro.lucros.ver')));

-- financial_transactions (o espelho do pagamento de uma conta privada no Extrato)
drop policy if exists "Authenticated users can view all financial transactions" on public.financial_transactions;
drop policy if exists "Authenticated users can update financial transactions" on public.financial_transactions;
drop policy if exists "Authenticated users can delete financial transactions" on public.financial_transactions;

create policy "Ver extrato (pagamentos privados exigem financeiro.lucros.ver)" on public.financial_transactions
  for select to authenticated
  using (not coalesce(reference_type = 'payable' and reference_id = any ((select public.private_payable_ids())::uuid[]), false)
         or (select public.current_user_can('financeiro.lucros.ver')));
create policy "Editar extrato (pagamentos privados exigem financeiro.lucros.ver)" on public.financial_transactions
  for update to authenticated
  using (not coalesce(reference_type = 'payable' and reference_id = any ((select public.private_payable_ids())::uuid[]), false)
         or (select public.current_user_can('financeiro.lucros.ver')));
create policy "Excluir extrato (pagamentos privados exigem financeiro.lucros.ver)" on public.financial_transactions
  for delete to authenticated
  using (not coalesce(reference_type = 'payable' and reference_id = any ((select public.private_payable_ids())::uuid[]), false)
         or (select public.current_user_can('financeiro.lucros.ver')));
-- O INSERT em financial_transactions continua liberado (policy existente "Authenticated users can create financial transactions").
