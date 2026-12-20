-- =====================================================================
-- Fotos dos Eventos (links de álbuns exibidos abaixo de Produtos)
-- ---------------------------------------------------------------------
-- Salva a lista de álbuns de fotos em public.configuracoes sob a chave
-- 'fotos_eventos' (leitura pública via policy config_ver já existente;
-- escrita restrita à diretoria via RPC security definer).
-- =====================================================================

create or replace function public.salvar_fotos_eventos(p_albuns jsonb)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_out   jsonb := '[]'::jsonb;
  v_el    jsonb;
  v_id    text;
  v_tit   text;
  v_url   text;
  v_data  text;
  v_desc  text;
  v_capa  text;
  v_idx   int := 0;
begin
  if not (public.tem_permissao('produtos') or public.tem_permissao('pedidos') or public.tem_permissao('usuarios')) then
    raise exception 'Só a diretoria pode gerenciar os links de fotos dos eventos.' using errcode = '42501';
  end if;

  if p_albuns is null or jsonb_typeof(p_albuns) <> 'array' then
    raise exception 'Lista de álbuns inválida.' using errcode = 'P0001';
  end if;

  if jsonb_array_length(p_albuns) > 50 then
    raise exception 'Limite máximo de 50 álbuns.' using errcode = 'P0001';
  end if;

  for v_el in select value from jsonb_array_elements(p_albuns)
  loop
    v_idx := v_idx + 1;
    if jsonb_typeof(v_el) <> 'object' then
      raise exception 'Álbum % inválido.', v_idx using errcode = 'P0001';
    end if;

    v_tit := left(regexp_replace(btrim(coalesce(v_el ->> 'titulo', '')), '\s+', ' ', 'g'), 100);
    if v_tit = '' then
      raise exception 'Informe o nome do evento no álbum %.', v_idx using errcode = 'P0001';
    end if;

    v_url := left(btrim(coalesce(v_el ->> 'url', '')), 600);
    if v_url !~* '^https?://[^\s/$.?#].[^\s]*$' then
      raise exception 'Link inválido no álbum "%". Use um endereço iniciado por https://.', v_tit using errcode = 'P0001';
    end if;

    v_id := left(regexp_replace(btrim(coalesce(v_el ->> 'id', '')), '[^A-Za-z0-9_-]', '', 'g'), 32);
    if v_id = '' then
      v_id := 'ft-' || v_idx::text;
    end if;

    v_data := left(regexp_replace(btrim(coalesce(v_el ->> 'data', '')), '\s+', ' ', 'g'), 40);
    v_desc := left(regexp_replace(btrim(coalesce(v_el ->> 'descricao', '')), '\s+', ' ', 'g'), 220);

    v_capa := btrim(coalesce(v_el ->> 'capa', ''));
    if v_capa <> '' then
      if not (
        v_capa ~* '^https?://[^\s]+$'
        or v_capa ~ '^assets/[A-Za-z0-9_./-]+$'
        or (v_capa ~ '^data:image/(jpeg|jpg|png|webp);base64,[A-Za-z0-9+/=]+$' and char_length(v_capa) <= 220000)
      ) then
        raise exception 'Imagem de capa inválida no álbum "%".', v_tit using errcode = 'P0001';
      end if;
    end if;

    v_out := v_out || jsonb_build_object(
      'id', v_id,
      'titulo', v_tit,
      'url', v_url,
      'data', v_data,
      'descricao', v_desc,
      'capa', v_capa
    );
  end loop;

  insert into public.configuracoes (chave, valor)
  values ('fotos_eventos', v_out)
  on conflict (chave) do update set valor = excluded.valor;

  return v_out;
end $$;

revoke execute on function public.salvar_fotos_eventos(jsonb) from public, anon;
grant  execute on function public.salvar_fotos_eventos(jsonb) to authenticated;
