# Banco de dados e login (Supabase)

O site usa o [Supabase](https://supabase.com) para o login dos clientes e da diretoria e para guardar
produtos, estoque, pedidos, ingressos, sócios e o financeiro.

- **Login**: com Google ou com um código de 6 números enviado por e-mail. Comprar exige conta.
- **Diretoria**: os papéis (Presidência, Financeiro, Loja, Portaria) ficam na tabela `equipe`, pelo e-mail.
  Os menus Portaria e Diretoria só aparecem para quem está nela.
- **Segurança**: todas as tabelas têm RLS (regras por linha). O navegador nunca grava pedido, estoque
  ou ingresso direto: isso passa por funções no banco (`criar_pedido`, `validar_codigo` etc.), que
  conferem o preço, o estoque e a permissão de quem chamou.
- **Reserva de estoque**: 15 minutos, atômica (dois clientes não conseguem pegar a última peça juntos).
- **Ingressos**: QR único, uso único, conferido no servidor.
- **Pix**: ainda simulado. Enquanto `configuracoes.pix_simulado` for `true`, o botão "Simular Pix pago"
  funciona. Quando o Pix real entrar, o webhook chama `confirmar_pagamento` com a chave secreta e esse
  valor passa para `false`.

## Arquivos

| Arquivo | O que é |
|---|---|
| `public/config.js` | URL e chave **pública** do projeto. Em branco = modo protótipo (tudo simulado) |
| `supabase/migrations/*_esquema_inicial.sql` | Tabelas, RLS e funções |
| `supabase/migrations/*_catalogo_inicial.sql` | Produtos, ingressos e planos de exemplo (copiados do `dados.js`) |
| `supabase/migrations/*_socio_brinde_retirada.sql` | Preço de sócio, brinde por valor e passe de retirada (RET-) |
| `supabase/migrations/*_reserva_atomica_estoque.sql` | Reserva atômica de 15 min no carrinho e no pedido com bloqueio por linha (`FOR UPDATE`) e expiração no banco |
| `supabase/migrations/*_turma_e_historico_socio.sql` | Campo Turma no perfil/pedido e registro histórico de preço de Sócio Croco e valor original no pedido |
| `supabase/migrations/*_turma_padronizada.sql` | Validação da lista padronizada de Turmas (1º ao 12º período e Externo) no perfil e nas funções de pedido |
| `supabase/migrations/*_plantao_e_desfazer_entrega.sql` | Fila de entregas do plantão (confirmar e desfazer entrega) e configuração pública da data/horário/local do próximo plantão |
| `supabase/migrations/*_colecoes_e_encomenda.sql` | Divisão de produtos em Coleções (Sob Encomenda, quantidade ilimitada) e Estoque (Pronta Entrega) com 3 itens exemplo da Coleção 2027 |
| `public/email-codigo-login.html` | Modelo do e-mail com o código (Magic Link e Confirm signup) |
| `public/vendor/supabase.js` | Biblioteca oficial supabase-js 2.120.1 (licença MIT) |

Depois que o Supabase está ligado, **produtos, preços e estoque se editam pelo site**, em
Diretoria › Produtos e Estoque. O `dados.js` só vale para o modo protótipo e para o catálogo inicial.

## Chaves

- **Publishable key** (`sb_publishable_...`) ou **anon**: pública, vai no `config.js`.
- **Secret key** / **service_role**: **nunca** no código nem em chat. Só nas variáveis secretas
  da Cloudflare (Workers › Settings › Variables and Secrets › tipo *Secret*), quando o Pix real for ligado.

## Configuração no painel do Supabase (uma vez)

1. **Criar as tabelas**: SQL Editor › New query › colar o conteúdo dos arquivos de
   `supabase/migrations/`, na ordem, e clicar em **Run**.
2. **Cadastrar a Presidência** (no SQL Editor):
   ```sql
   insert into public.equipe (email, nome, papel) values ('email-da-presidencia@gmail.com', 'Presidência', 'presidente');
   ```
   Depois disso a Presidência cadastra o resto da equipe pelo site, em Diretoria › Equipe.
3. **Endereço do site**: Authentication › URL Configuration
   - Site URL: `https://site-atl-tica.aamu.workers.dev`
   - Redirect URLs: `https://site-atl-tica.aamu.workers.dev/**` (e o domínio `.com.br` quando existir)
4. **Código de 6 números no e-mail**: Authentication › Emails › Templates › **Magic Link** e também
   **Confirm signup**: troque o texto por algo com `{{ .Token }}`, por exemplo:
   ```html
   <h2>Seu código da Atlética Medicina Univaço</h2>
   <p>Digite este código no site para entrar: <b style="font-size:24px">{{ .Token }}</b></p>
   <p>Ele vale por 1 hora. Se não foi você, ignore este e-mail.</p>
   ```
   Em Authentication › Providers › Email, deixe o tamanho do código (Email OTP Length) em 6.
5. **E-mail de verdade (SMTP)**: o envio padrão do Supabase só manda para quem é membro da organização
   e no máximo 2 e-mails por hora. Para os clientes receberem o código, ligue um SMTP grátis
   (ex.: Resend ou Brevo) em Authentication › Emails › SMTP Settings.
6. **Login com Google**: criar um "OAuth client" no Google Cloud Console (tipo Web), colar o Client ID e
   o Client Secret em Authentication › Providers › Google. A URL de retorno que o Google pede é a
   que aparece nessa tela do Supabase (`https://<projeto>.supabase.co/auth/v1/callback`).
