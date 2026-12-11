// Reemplaza estos valores por los datos de Project Settings > API en Supabase.
const SUPABASE_URL = 'https://TU-PROYECTO.supabase.co';
const SUPABASE_ANON_KEY = 'TU_SUPABASE_ANON_KEY';

if (!window.supabase) {
  throw new Error('No se cargó Supabase JS. Verifica la conexión y el CDN.');
}

window.supabaseClient = window.supabase.createClient(SUPABASE_URL, SUPABASE_ANON_KEY);

window.verificarSesion = async function verificarSesion() {
  const { data, error } = await window.supabaseClient.auth.getSession();
  if (error) throw error;
  return data.session;
};

window.cerrarSesion = async function cerrarSesion() {
  const { error } = await window.supabaseClient.auth.signOut();
  if (error) throw error;
};

window.formatearCOP = function formatearCOP(valor) {
  const numero = Number(valor);
  return `$ ${new Intl.NumberFormat('es-CO', { maximumFractionDigits: 0 }).format(Number.isFinite(numero) ? numero : 0)}`;
};
