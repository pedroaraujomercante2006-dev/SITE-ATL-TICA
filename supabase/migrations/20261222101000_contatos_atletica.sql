-- =====================================================================
-- Contatos das Áreas da Atlética (cartões quadrados com foto e função)
-- ---------------------------------------------------------------------
-- Salva a lista de contatos em public.configuracoes sob a chave
-- 'contatos_atletica' (leitura pública via policy config_ver já
-- existente; escrita restrita à diretoria via RPC security definer).
-- =====================================================================

create or replace function public.salvar_contatos(p_contatos jsonb)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_out    jsonb := '[]'::jsonb;
  v_el     jsonb;
  v_id     text;
  v_area   text;
  v_funcao text;
  v_nome   text;
  v_tel    text;
  v_obs    text;
  v_foto   text;
  v_idx    int := 0;
begin
  if not (public.tem_permissao('produtos') or public.tem_permissao('pedidos') or public.tem_permissao('usuarios')) then
    raise exception 'Só a diretoria pode gerenciar os contatos da Atlética.' using errcode = '42501';
  end if;

  if p_contatos is null or jsonb_typeof(p_contatos) <> 'array' then
    raise exception 'Lista de contatos inválida.' using errcode = 'P0001';
  end if;

  if jsonb_array_length(p_contatos) > 40 then
    raise exception 'Limite máximo de 40 contatos cadastrados.' using errcode = 'P0001';
  end if;

  for v_el in select value from jsonb_array_elements(p_contatos)
  loop
    v_idx := v_idx + 1;
    if jsonb_typeof(v_el) <> 'object' then
      raise exception 'Contato % inválido.', v_idx using errcode = 'P0001';
    end if;

    v_area   := left(regexp_replace(btrim(coalesce(v_el ->> 'area', '')), '\s+', ' ', 'g'), 80);
    v_funcao := left(regexp_replace(btrim(coalesce(v_el ->> 'funcao', '')), '\s+', ' ', 'g'), 80);
    v_nome   := left(regexp_replace(btrim(coalesce(v_el ->> 'nome', '')), '\s+', ' ', 'g'), 80);
    if v_nome = '' and v_funcao = '' and v_area = '' then
      raise exception 'Informe pelo menos o nome, a função ou a área no contato %.', v_idx using errcode = 'P0001';
    end if;

    v_tel := regexp_replace(coalesce(v_el ->> 'telefone', ''), '\D', '', 'g');
    if v_tel <> '' and (char_length(v_tel) < 10 or char_length(v_tel) > 11) then
      raise exception 'Telefone inválido em "%". Informe DDD + número (10 ou 11 dígitos).', coalesce(nullif(v_nome, ''), nullif(v_funcao, ''), v_area) using errcode = 'P0001';
    end if;

    v_obs := left(regexp_replace(btrim(coalesce(v_el ->> 'obs', '')), '\s+', ' ', 'g'), 180);

    v_foto := btrim(coalesce(v_el ->> 'foto', ''));
    if v_foto <> '' then
      if not (
        v_foto ~* '^https?://[^\s]+$'
        or v_foto ~ '^assets/[A-Za-z0-9_./-]+$'
        or (v_foto ~ '^data:image/(jpeg|jpg|png|webp);base64,[A-Za-z0-9+/=]+$' and char_length(v_foto) <= 220000)
      ) then
        raise exception 'Foto inválida no contato "%".', coalesce(nullif(v_nome, ''), nullif(v_funcao, ''), v_area) using errcode = 'P0001';
      end if;
    end if;

    v_id := left(regexp_replace(btrim(coalesce(v_el ->> 'id', '')), '[^A-Za-z0-9_-]', '', 'g'), 36);
    if v_id = '' then
      v_id := 'ct-' || v_idx::text;
    end if;

    v_out := v_out || jsonb_build_object(
      'id', v_id,
      'area', v_area,
      'funcao', v_funcao,
      'nome', v_nome,
      'telefone', v_tel,
      'obs', v_obs,
      'foto', v_foto
    );
  end loop;

  insert into public.configuracoes (chave, valor)
  values ('contatos_atletica', v_out)
  on conflict (chave) do update set valor = excluded.valor;

  return v_out;
end $$;

revoke execute on function public.salvar_contatos(jsonb) from public, anon;
grant  execute on function public.salvar_contatos(jsonb) to authenticated;
