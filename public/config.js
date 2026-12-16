/* =====================================================================
   LIGAÇÃO COM O SUPABASE (banco de dados e login)
   ---------------------------------------------------------------------
   Aqui vão só as chaves PÚBLICAS do projeto no Supabase. Elas podem
   ficar no código: quem protege os dados são as regras de segurança
   (RLS) do banco, em supabase/migrations/.

   NUNCA coloque aqui a "secret key" nem a "service_role". Essas ficam
   só nas variáveis secretas da Cloudflare.

   Com url e chave em branco, o site funciona no modo protótipo
   (tudo simulado, dados só no navegador de quem usa).
   ===================================================================== */
window.SUPABASE = {
  url: "https://vgveqkbihhptdgwggrqu.supabase.co",  // Project URL, ex.: "https://abcdefgh.supabase.co"
  chave: "sb_publishable_sf_9CiPZqpefAGTok3I19g_kEfCzszx",  // Publishable key (sb_publishable_...) ou anon public
};
