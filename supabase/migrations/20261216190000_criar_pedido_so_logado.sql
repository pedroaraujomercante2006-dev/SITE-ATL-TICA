-- criar_pedido só para quem entrou na conta (a função nova nasceu executável por todos).
-- Roda DEPOIS de 20261216180000_reserva_atomica_estoque.sql.
revoke execute on function public.criar_pedido(jsonb, boolean, text) from public, anon;
grant execute on function public.criar_pedido(jsonb, boolean, text) to authenticated;
