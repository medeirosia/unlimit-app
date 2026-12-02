-- Privacidade no financeiro: duas permissões novas.
-- financeiro.contas.ver_saldos -> ver saldo calculado e saldo real de cada conta.
-- financeiro.lucros.ver        -> ver os lançamentos das categorias privadas (Distribuição de Lucros).
-- Liberadas para os grupos "Acesso Total" e "Financeiro Completo". O grupo "Financeiro Restrito" fica sem.

do $$
begin
  if not exists (select 1 from public.permission_keys where key = 'financeiro.contas.ver_saldos') then
    update public.permission_keys set sort_order = sort_order + 1 where sort_order >= 24;
    insert into public.permission_keys (key, label, category, description, is_dynamic, sort_order)
    values ('financeiro.contas.ver_saldos', 'Ver saldo e saldo real das contas', 'Financeiro',
            'Mostra o saldo e o saldo real de cada conta na aba Contas, ao editar a conta e na transferência.', false, 24);
  end if;

  if not exists (select 1 from public.permission_keys where key = 'financeiro.lucros.ver') then
    update public.permission_keys set sort_order = sort_order + 1
     where sort_order > (select sort_order from public.permission_keys where key = 'financeiro.pagar.acessar');
    insert into public.permission_keys (key, label, category, description, is_dynamic, sort_order)
    values ('financeiro.lucros.ver', 'Ver distribuição de lucros', 'Financeiro',
            'Mostra os lançamentos das categorias privadas (Distribuição de Lucros) em Contas a Pagar e no Extrato. Sem ela, o banco não devolve esses lançamentos.',
            false, (select sort_order + 1 from public.permission_keys where key = 'financeiro.pagar.acessar'));
  end if;
end $$;

insert into public.permission_group_items (group_id, permission_key, resource_id)
select g.id, k.key, null
from public.permission_groups g
cross join (values ('financeiro.contas.ver_saldos'), ('financeiro.lucros.ver')) as k(key)
where g.name in ('Acesso Total', 'Financeiro Completo')
  and not exists (
    select 1 from public.permission_group_items i
    where i.group_id = g.id and i.permission_key = k.key and i.resource_id is null
  );
