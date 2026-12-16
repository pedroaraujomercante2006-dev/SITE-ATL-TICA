# Site da Atlética Medicina Univaço

Site da loja da atlética: plano de sócio, ingressos das calouradas e eventos, e produtos oficiais.

> **Situação atual: protótipo.** O visual e as telas estão prontos, mas o pagamento Pix,
> o login e o envio pelo WhatsApp ainda são **simulados**. Os dados ficam só no navegador
> de quem está usando. Não use para vender de verdade até a parte de pagamento ser ligada.

## O que tem em cada arquivo

| Arquivo | Para que serve | Precisa mexer? |
|---|---|---|
| `dados.js` | **Produtos, preços, estoques, ingressos e planos de sócio** | **Sim, é aqui que se edita** |
| `fotos/` | Fotos dos produtos (opcional) | Só para pôr fotos |
| `index.html` | O site inteiro: visual, carrinho, portaria, área da diretoria | Só para mudar textos ou o layout |
| `logo.webp` | Logo da atlética | Só se o logo mudar |

## Como mudar um preço, produto ou ingresso (pelo navegador, sem instalar nada)

1. Abra o arquivo [`dados.js`](dados.js) aqui no GitHub.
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

1. Entre na pasta [`fotos/`](fotos), clique em **Add file → Upload files** e envie a foto
   (de preferência quadrada, JPG, nome sem espaço, por exemplo `camisa-2027.jpg`).
2. No `dados.js`, troque `foto: null` por `foto: "fotos/camisa-2027.jpg"` no produto.

## Editar com uma IA (Claude, Gemini, ChatGPT, Copilot...)

Dê à IA acesso a este repositório (ou cole o `dados.js` na conversa) e peça em português, por exemplo:

> "No arquivo dados.js, abra o 2º lote da Calourada 2027/1 por R$ 50, com 150 ingressos,
> e marque o 1º lote como esgotado."

Instruções para a IA que for editar:

- Produtos, preços, estoques, ingressos e planos de sócio ficam **somente** em `dados.js`
  (objeto `window.DADOS`, listas `planosSocio`, `ingressos` e `produtos`). Não coloque esses
  dados dentro do `index.html`.
- O `index.html` lê `window.DADOS` ao abrir. Quando `dados.js` muda, o site descarta a cópia
  guardada no navegador e passa a seguir o arquivo.
- O site é HTML, CSS e JavaScript puro, sem etapa de build e sem dependências para instalar.
  Mantenha assim.
- Textos visíveis em português do Brasil.
- Nunca coloque chaves, senhas ou tokens (Mercado Pago, Supabase etc.) no código: elas vão nas
  variáveis de ambiente do Cloudflare Pages.

## Ver o site no próprio computador

Baixe o repositório (botão verde **Code → Download ZIP**), descompacte e abra o `index.html`
no navegador.

## Onde o site fica publicado

No **Cloudflare Pages**, ligado a este repositório. Cada alteração salva aqui no GitHub
atualiza o site sozinha. Configuração usada:

- Framework preset: **None**
- Build command: *(vazio)*
- Build output directory: `/`

## Próximos passos (para vender de verdade)

1. Diretoria confirmar preços, estoques, datas dos eventos e valores do sócio no `dados.js`.
2. Ligar pagamento Pix real (Mercado Pago) com confirmação automática.
3. Banco de dados e login de verdade (Supabase), para pedidos, ingressos e carteirinhas
   valerem em qualquer celular e a portaria conferir os ingressos de todo mundo.
4. Domínio próprio `.com.br` (registro.br) apontando para o Cloudflare Pages.

As contas (GitHub, Cloudflare, Mercado Pago, domínio) devem ficar num e-mail da própria
atlética, para passar de uma gestão para a outra.
