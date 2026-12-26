# Site da Atlética Medicina Univaço

Site da loja da atlética: plano de sócio, ingressos das calouradas e eventos, e produtos oficiais.

> **Situação atual: teste.** O login e o banco de dados são reais (Supabase, veja
> [SUPABASE.md](SUPABASE.md)) quando `public/config.js` tem as chaves públicas; sem elas o site roda
> no modo protótipo, com tudo simulado. O pagamento Pix e o WhatsApp ainda são **simulados**.
> Não use para vender de verdade até o Pix real ser ligado.

## O que tem em cada arquivo

| Arquivo | Para que serve | Precisa mexer? |
|---|---|---|
| `public/dados.js` | **Produtos, preços, estoques, ingressos e planos de sócio** (modo protótipo e catálogo inicial) | Só no modo protótipo. Com o Supabase ligado, edite pelo site em Diretoria › Produtos |
| `public/config.js` | Chaves **públicas** do Supabase | Só uma vez, ao ligar o banco |
| `supabase/migrations/` | Tabelas, regras de segurança e funções do banco | Só para mudar o banco (veja SUPABASE.md) |
| `public/fotos/` | Fotos dos produtos (opcional) | Só para pôr fotos |
| `public/index.html` | O site inteiro: visual, carrinho, portaria, área da diretoria | Só para mudar textos ou o layout |
| `public/logo.webp` | Logo da atlética | Só se o logo mudar |
| `public/_headers` | Regras de segurança e cache da hospedagem | Só se o site passar a carregar algo de outro endereço |
| `public/assets/compartilhar.jpg` | Imagem que aparece quando alguém manda o link no WhatsApp | Se quiser trocar a arte |

## Como mudar um preço, produto ou ingresso (pelo navegador, sem instalar nada)

1. Abra o arquivo [`public/dados.js`](public/dados.js) aqui no GitHub.
2. Clique no ícone de **lápis** (✏️ "Edit this file"), no canto de cima à direita.
3. Mude o que quiser. Exemplo, para a camisa passar a custar R$ 95,00:
   ```js
   { id: "p-camisa", nome: "Camisa oficial 2027", ... preco: 95, ... }
   ```
4. Clique em **Commit changes** (botão verde) e confirme.
5. Em 1 ou 2 minutos o site publicado já mostra a mudança.

Regras para não quebrar nada:

- Preço com **ponto**, não vírgula: `89.90`.
- Texto sempre entre aspas: `"Caneca do Croco"`.
- `estoque: 0` mostra o item como esgotado.
- Para **criar** um item, copie uma linha `{ ... },` inteira, cole logo abaixo e troque o `id`
  (sem espaço, sem acento, sem repetir) e os outros campos.
- Para **tirar** um item da loja, apague a linha dele inteira.
- Não troque o `id` de um item que já foi vendido.

### Pôr foto num produto

1. Entre na pasta [`public/fotos/`](public/fotos), clique em **Add file → Upload files** e envie a foto
   (de preferência quadrada, JPG, nome sem espaço, por exemplo `camisa-2027.jpg`).
2. No `dados.js`, troque `foto: null` por `foto: "fotos/camisa-2027.jpg"` no produto.

## Editar com uma IA (Claude, Gemini, ChatGPT, Copilot...)

Dê à IA acesso a este repositório (ou cole o `dados.js` na conversa) e peça em português, por exemplo:

> "No arquivo dados.js, abra o 2º lote da Calourada 2027/1 por R$ 50, com 150 ingressos,
> e marque o 1º lote como esgotado."

Instruções para a IA que for editar:

- Os arquivos do site ficam na pasta `public/`. Produtos, preços, estoques, ingressos e planos de sócio ficam **somente** em `public/dados.js`
  (objeto `window.DADOS`, listas `planosSocio`, `ingressos` e `produtos`). Não coloque esses
  dados dentro do `index.html`.
- O `index.html` lê `window.DADOS` ao abrir. Quando `dados.js` muda, o site descarta a cópia
  guardada no navegador e passa a seguir o arquivo.
- O site é HTML, CSS e JavaScript puro, sem etapa de build e sem dependências para instalar.
  Mantenha assim.
- Textos visíveis em português do Brasil.
- Nunca coloque chaves, senhas ou tokens (Mercado Pago, Supabase etc.) no código: elas vão nas
  variáveis de ambiente da Cloudflare.

## Ver o site no próprio computador

Baixe o repositório (botão verde **Code → Download ZIP**), descompacte e abra o `public/index.html`
no navegador.

## Onde o site fica publicado

No **Cloudflare Workers**, ligado a este repositório: https://site-atl-tica.aamu.workers.dev/
Cada alteração salva na versão principal (`main`) atualiza o site sozinha em 1 ou 2 minutos.
A configuração está em `wrangler.jsonc`: publica tudo o que estiver na pasta `public/`.
Arquivos fora de `public/` (como este README) não aparecem no site.

## Próximos passos (para vender de verdade)

1. Diretoria confirmar preços, estoques, datas dos eventos e valores do sócio no `dados.js`.
2. Ligar pagamento Pix real (Mercado Pago) com confirmação automática.
3. Banco de dados e login de verdade (Supabase), para pedidos, ingressos e carteirinhas
   valerem em qualquer celular e a portaria conferir os ingressos de todo mundo.
4. Domínio próprio `.com.br` (registro.br) apontando para o site na Cloudflare.

As contas (GitHub, Cloudflare, Mercado Pago, domínio) devem ficar num e-mail da própria
atlética, para passar de uma gestão para a outra.
