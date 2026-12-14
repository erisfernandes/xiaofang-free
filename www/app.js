'use strict';
/* xiaofang-free settings page. Talks to cgi-bin/api. The password never travels in clear:
   the page sends md5(user:xiaofang-free:password) once when it is set, and a one-time proof to sign in. */

const VERSION = '1.4.0';
// a page kept by the browser from an older version with this newer code: fetch the page again, once (13/12/2026)
if (document.querySelector('meta[name="xf-v"]')?.content !== '?v=' + VERSION && location.search !== '?v=' + VERSION) location.replace('?v=' + VERSION);
const REALM = 'xiaofang-free';

// ---------- MD5 (RFC 1321) ----------
function md5b(b) { // bytes in, 16 bytes out
  const n = ((b.length + 8 >> 6) + 1) * 16, w = new Array(n).fill(0);
  for (let i = 0; i < b.length; i++) w[i >> 2] |= b[i] << (i % 4 * 8);
  w[b.length >> 2] |= 0x80 << (b.length % 4 * 8); w[n - 2] = b.length * 8;
  const K = [], S = [7,12,17,22,5,9,14,20,4,11,16,23,6,10,15,21];
  for (let i = 0; i < 64; i++) K[i] = Math.floor(Math.abs(Math.sin(i + 1)) * 2 ** 32) | 0;
  let [a0, b0, c0, d0] = [0x67452301, 0xefcdab89 | 0, 0x98badcfe | 0, 0x10325476];
  for (let j = 0; j < n; j += 16) {
    let [a, b1, c, d] = [a0, b0, c0, d0];
    for (let i = 0; i < 64; i++) {
      let f, g, r = i >> 4;
      if (r === 0) { f = (b1 & c) | (~b1 & d); g = i; }
      else if (r === 1) { f = (d & b1) | (~d & c); g = (5 * i + 1) % 16; }
      else if (r === 2) { f = b1 ^ c ^ d; g = (3 * i + 5) % 16; }
      else { f = c ^ (b1 | ~d); g = 7 * i % 16; }
      const s = S[r * 4 + i % 4], t = d; d = c; c = b1;
      const x = (a + f + K[i] + w[j + g]) | 0;
      b1 = (b1 + (x << s | x >>> (32 - s))) | 0; a = t;
    }
    a0 = a0 + a | 0; b0 = b0 + b1 | 0; c0 = c0 + c | 0; d0 = d0 + d | 0;
  }
  return Uint8Array.from([a0, b0, c0, d0].flatMap(v => [0, 8, 16, 24].map(s => v >>> s & 255)));
}
const md5 = str => [...md5b(new TextEncoder().encode(str))].map(x => x.toString(16).padStart(2, '0')).join('');
// MD5 crypt ($1$), the password format the camera's libc and dropbear understand
function md5crypt(pw, salt) {
  const e = s => new TextEncoder().encode(s), cat = (...a) => { const o = new Uint8Array(a.reduce((n, x) => n + x.length, 0)); let i = 0; a.forEach(x => { o.set(x, i); i += x.length; }); return o; };
  const P = e(pw), S = e(salt), c = [P, e('$1$'), S];
  let f = md5b(cat(P, S, P));
  for (let l = P.length; l > 0; l -= 16) c.push(f.slice(0, Math.min(16, l)));
  for (let i = P.length; i; i >>= 1) c.push(i & 1 ? new Uint8Array(1) : P.slice(0, 1));
  f = md5b(cat(...c));
  for (let i = 0; i < 1000; i++) f = md5b(cat(i & 1 ? P : f, ...(i % 3 ? [S] : []), ...(i % 7 ? [P] : []), i & 1 ? f : P));
  const A = './0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz', b64 = (v, n) => { let s = ''; while (n--) { s += A[v & 63]; v >>= 6; } return s; };
  return '$1$' + salt + '$' + [[0, 6, 12], [1, 7, 13], [2, 8, 14], [3, 9, 15], [4, 10, 5]].map(([x, y, z]) => b64(f[x] << 16 | f[y] << 8 | f[z], 4)).join('') + b64(f[11], 2);
}
console.assert(md5crypt('password', 'saltsalt') === '$1$saltsalt$qjXMvbEw8oaL.CzflDtaK/', 'md5crypt');
console.assert(md5('') === 'd41d8cd98f00b204e9800998ecf8427e' && md5('abc') === '900150983cd24fb0d6963f7d28e17f72', 'md5');

// ---------- languages (English is the base; add a dictionary to add a language) ----------
const PT = {
  'Sign in to the camera.': 'Entre na câmera.', 'Create the user and password for this camera.': 'Crie o usuário e a senha desta câmera.',
  'User': 'Usuário', 'Password': 'Senha', 'Repeat the password': 'Repita a senha', 'Sign in': 'Entrar', 'Create': 'Criar', 'Sign out': 'Sair',
  'Status': 'Estado', 'Image': 'Imagem', 'Night vision and lights': 'Visão noturna e luzes', 'Video': 'Vídeo', 'Wi-Fi': 'Wi-Fi',
  'Date and time': 'Data e hora', 'System': 'Sistema', 'Refresh': 'Atualizar', 'Night vision': 'Visão noturna', 'Light': 'Luz',
  'Address': 'Endereço', 'Camera time': 'Hora da câmera', 'Running for': 'Ligada há', 'Memory card': 'Cartão de memória', 'Recording': 'Gravação', 'Record': 'Gravar', 'Always': 'Sempre', 'By schedule': 'Por horário', 'On motion': 'Com movimento', 'From': 'Das', 'Until': 'Até', 'Quality': 'Qualidade', 'Free on the card': 'Livre no cartão', 'Recordings': 'Gravações', 'Keep': 'Manter', 'Microphone': 'Microfone', 'The card fills': 'Encher o cartão', 'Keep until': 'Manter até', 'Day': 'Dia', 'Any time': 'Qualquer hora', 'Show more': 'Mostrar mais', '1 day': '1 dia', '3 days': '3 dias', '7 days': '7 dias', '14 days': '14 dias', '30 days': '30 dias', 'Leave free': 'Deixar livre', 'Download': 'Baixar', 'Motion': 'Movimento', 'Motion detection': 'Detectar movimento', 'Sensitivity': 'Sensibilidade', 'Medium': 'Média', 'High': 'Alta', 'Low': 'Baixa', 'Send to': 'Enviar para', 'An ntfy topic on the home network, over HTTP': 'Um tópico do ntfy na rede de casa, por HTTP', 'Test notice': 'Aviso de teste', 'Webhook of an automation, over HTTP': 'Webhook de uma automação, por HTTP', 'Send': 'Enviar', 'Last motion': 'Último movimento', 'None yet': 'Nenhum ainda', 'Notice sent.': 'Aviso enviado.', 'The notice did not go out.': 'O aviso não saiu.', 'Processor': 'Processador', 'Memory': 'Memória', '{1}% in use': '{1}% em uso',
  'Video addresses': 'Endereços do vídeo', 'Brightness': 'Brilho', 'Contrast': 'Contraste', 'Saturation': 'Saturação', 'Sharpness': 'Nitidez',
  'Mirror': 'Espelhar', 'Upside down': 'De cabeça para baixo', 'Automatic': 'Automático', 'On': 'Ligada', 'Off': 'Desligada',
  'Status light': 'Luz de estado', 'Automatic: orange while connecting, blue on Wi-Fi.': 'Automático: laranja enquanto conecta, azul no Wi-Fi.',
  'Blue': 'Azul', 'Orange': 'Laranja', 'High definition': 'Alta definição', 'Low definition': 'Baixa definição',
  'Search networks': 'Procurar redes', 'Network name': 'Nome da rede', 'Network password': 'Senha da rede', 'Camera name': 'Nome da câmera',
  'Save and restart': 'Salvar e reiniciar', "Use this device's time": 'Usar a hora deste aparelho', 'Time zone': 'Fuso horário',
  'Time server': 'Servidor de hora', 'Save': 'Salvar', 'Current password': 'Senha atual', 'New password': 'Nova senha',
  'Change password': 'Trocar a senha', 'The same user and password open this page and the video (RTSP).': 'O mesmo usuário e senha abrem esta página e o vídeo (RTSP).',
  'Restart the video': 'Reiniciar o vídeo', 'Restart the camera': 'Reiniciar a câmera', 'Restart': 'Reiniciar', 'Log': 'Registro',
  'Cancel': 'Cancelar', 'Confirm': 'Confirmar', 'Running': 'Rodando', 'Stopped': 'Parado', 'Day': 'Dia', 'Night': 'Noite',
  'Not connected': 'Sem conexão', 'Saved.': 'Salvo.', 'Wrong user or password.': 'Usuário ou senha errados.',
  'The passwords are different.': 'As senhas são diferentes.',
  'The camera did not answer.': 'A câmera não respondeu.', 'Password changed.': 'Senha trocada.', 'Copied.': 'Copiado.', 'Copy': 'Copiar',
  'Restart the camera now?': 'Reiniciar a câmera agora?', 'The camera is restarting. Wait 1 minute.': 'A câmera está reiniciando. Espere 1 minuto.',
  'Save the Wi-Fi and restart the camera? If the data is wrong, put wifi.txt on the card to fix it.': 'Salvar o Wi-Fi e reiniciar a câmera? Se os dados estiverem errados, ponha o wifi.txt no cartão para corrigir.',
  'Searching...': 'Procurando...', 'No network found.': 'Nenhuma rede encontrada.', 'Use': 'Usar', 'Clock set.': 'Hora acertada.',
  'Video restarted.': 'Vídeo reiniciado.', 'Network': 'Rede', 'Address mode': 'Endereço', 'Fixed': 'Fixo',
  'Camera address': 'Endereço da câmera', 'Network mask': 'Máscara de rede', 'Gateway': 'Gateway', 'DNS server': 'Servidor DNS',
  'Proxy': 'Proxy', 'Language': 'Idioma', 'Sending the update': 'Enviando a atualização', 'Installing': 'Instalando', 'Restarting the camera': 'Reiniciando a câmera', 'Close': 'Fechar', 'Package installed.': 'Pacote instalado.', 'Updated': 'Atualizado', 'Version {1}': 'Versão {1}', 'Waiting for the camera...': 'Esperando a câmera...', 'The camera took too long. Reloading the page.': 'A câmera demorou. Recarregando a página.', 'Update failed': 'A atualização falhou', 'Remote access (SSH)': 'Acesso remoto (SSH)', 'SSH password (user root)': 'Senha do SSH (usuário root)',
  'Save the network and restart the camera? If the camera does not come back, remove the card, delete the NET_ lines from xiaofang/config.txt and put the card back.': 'Salvar a rede e reiniciar a câmera? Se ela não voltar, tire o cartão, apague as linhas NET_ do xiaofang/config.txt e ponha o cartão de volta.',
  'Turn on': 'Ativar', 'Keep me signed in': 'Manter conectado', 'MIT license': 'Licença MIT.', 'Version': 'Versão', 'Update': 'Atualizar', 'Choose file': 'Escolher arquivo', 'Choose the xiaofang.tar of the new version. The camera restarts.': 'Escolha o xiaofang.tar da versão nova. A câmera reinicia.', 'Updated. The camera is restarting.': 'Atualizado. A câmera está reiniciando.', 'Invalid package.': 'Pacote inválido.', 'Xiaomi firmware {1}': 'firmware Xiaomi {1}', 'Change user': 'Trocar o usuário', 'Create the SSH password': 'Criar a senha do SSH', 'Change the SSH password': 'Trocar a senha do SSH', 'SSH password': 'Senha do SSH', 'User: root': 'Usuário: root', 'Lights': 'Luzes', 'Name on the network': 'Nome na rede', 'Password set.': 'Senha definida.', 'Invalid value.': 'Valor inválido.', 'Date and time on the video': 'Data e hora no vídeo', 'Main stream': 'Fluxo principal', 'Light stream': 'Fluxo leve',
  '{1} of {2} used': '{1} de {2} usados', 'Signal {1}%': 'Sinal {1}%',
};
const LANG = localStorage.getItem('xf-lang') || '';   // chosen in System, per browser; empty follows the browser
const DIC = (LANG ? LANG === 'pt' : /^pt/i.test(navigator.language)) ? PT : {};
const t = (s, ...v) => (DIC[s] || s).replace(/\{(\d)\}/g, (_, i) => v[i - 1]);
const $ = id => document.getElementById(id);
document.documentElement.lang = DIC === PT ? 'pt-BR' : 'en';
document.querySelectorAll('[data-t]').forEach(e => { e.textContent = t(e.dataset.t); });
$('idioma').value = LANG;
$('idioma').onchange = e => { e.target.value ? localStorage.setItem('xf-lang', e.target.value) : localStorage.removeItem('xf-lang'); location.reload(); };
// ---------- balloon: one element fixed to the window, so no panel or list can hide it ----------
const dica = Object.assign(document.createElement('div'), { id: 'dica', hidden: true }); dica.setAttribute('role', 'tooltip'); document.body.append(dica);
function mostrarDica(e) {
  const alvo = e.target.closest?.('[data-dica]'); if (!alvo) return;
  dica.textContent = alvo.dataset.dica; dica.hidden = false;
  const a = alvo.getBoundingClientRect(), d = dica.getBoundingClientRect(), m = 8;
  const embaixo = a.bottom + m + d.height <= innerHeight;   // below when it fits, above otherwise
  dica.style.top = (embaixo ? a.bottom + m : a.top - m - d.height) + 'px';
  dica.style.left = Math.max(m, Math.min(a.right - d.width, innerWidth - m - d.width)) + 'px';   // right-aligned, kept inside the window
}
function esconderDica(e) { if (!e.relatedTarget?.closest?.('[data-dica]') || e.type === 'scroll') dica.hidden = true; }
document.addEventListener('pointerover', mostrarDica); document.addEventListener('focusin', mostrarDica);
document.addEventListener('pointerout', esconderDica); document.addEventListener('focusout', esconderDica);
addEventListener('scroll', esconderDica, true);
document.querySelectorAll('[data-dica-t]').forEach(e => { e.dataset.dica = t(e.dataset.dicaT); e.setAttribute('aria-label', e.dataset.dica); });
// focus ring only while moving with Tab
addEventListener('keydown', e => { if (e.key === 'Tab') document.documentElement.classList.add('tecla'); });
addEventListener('pointerdown', () => document.documentElement.classList.remove('tecla'));
$('versao').textContent = 'xiaofang-free ' + VERSION;

// ---------- list in the page style: wraps each select.campo, the select keeps the value ----------
function escolha(sel) {
  const box = document.createElement('div'), bt = document.createElement('button'), txt = document.createElement('span'), lista = document.createElement('div');
  box.className = 'escolha'; bt.type = 'button'; bt.className = 'campo escolher'; bt.setAttribute('aria-haspopup', 'listbox'); bt.setAttribute('aria-expanded', 'false');
  bt.innerHTML = '<svg class="i"><use href="#i-down"/></svg>'; bt.prepend(txt);
  lista.className = 'flutua'; lista.setAttribute('role', 'listbox'); lista.hidden = true;
  sel.replaceWith(box); box.append(sel, bt, lista);
  const fechar = () => { lista.hidden = true; bt.setAttribute('aria-expanded', 'false'); };
  sel.atualizar = () => { txt.textContent = sel.selectedOptions[0]?.textContent || ''; };
  bt.onclick = () => {
    if (!lista.hidden) return fechar();
    lista.replaceChildren(...[...sel.options].map(o => {
      const b = document.createElement('button'); b.type = 'button'; b.className = 'opcao'; b.setAttribute('role', 'option');
      b.textContent = o.textContent; b.setAttribute('aria-selected', o.value === sel.value);
      b.onclick = () => { fechar(); bt.focus(); if (sel.value !== o.value) { sel.value = o.value; sel.atualizar(); sel.dispatchEvent(new Event('change')); } };
      return b;
    }));
    lista.hidden = false; bt.setAttribute('aria-expanded', 'true');
    (lista.querySelector('[aria-selected="true"]') || lista.firstChild)?.focus();
  };
  box.addEventListener('keydown', e => { if (e.key === 'Escape') { fechar(); bt.focus(); } });
  document.addEventListener('click', e => { if (!box.contains(e.target)) fechar(); });
  sel.atualizar();
}

// ---------- talking to the camera ----------
async function api(what, body) {
  const op = { headers: { 'X-XF': '1' }, credentials: 'same-origin', signal: AbortSignal.timeout(what === 'update' ? 120000 : 20000) };   // never wait forever on a busy camera
  if (body) { op.method = 'POST'; op.body = Object.entries(body).map(([k, v]) => k + '=' + v).join('\n') + '\n'; }
  let r;
  try { r = await fetch('cgi-bin/api?' + what, op); } catch { throw new Error(t('The camera did not answer.')); }
  const j = await r.json().catch(() => ({ error: 'The camera did not answer.' }));   // broken answer: an error, never a stuck page
  if (r.status === 401) { mostrarEntrar(j); throw new Error(''); }
  if (!r.ok || j.error) throw new Error(j.error ? t(j.error) : t('The camera did not answer.'));
  return j;
}
let avisoTimer;
function aviso(msg, ruim) {
  if (!msg) return;
  const a = $('aviso'); a.innerHTML = `<svg class="i"><use href="#i-${ruim ? 'alerta' : 'ok'}"/></svg><span></span>`;
  a.lastChild.textContent = msg; a.classList.toggle('ruim', !!ruim);
  clearTimeout(avisoTimer); avisoTimer = setTimeout(() => { a.textContent = ''; }, 3000);
}
const falha = e => aviso(e.message, true);
function confirmar(msg) {
  const d = $('confirma'); $('confirma-txt').textContent = msg; d.showModal();
  return new Promise(ok => d.querySelectorAll('button').forEach(b => { b.onclick = () => { d.close(); ok(b.value === 'sim'); }; }));
}
const semAspas = s => !/["\\\n\r]/.test(s);

// ---------- sign in / first access ----------
let estado = {}, nonce = '';
function tirarSplash() { const s = $('splash'); if (s && !s.classList.contains('sai')) { s.classList.add('sai'); setTimeout(() => s.remove(), 400); } }
function mostrarEntrar(j) {
  tirarSplash();
  nonce = j.nonce || '';
  $('sistema').hidden = true; $('entrar').hidden = false;
  const criar = !!j.setup;
  $('entrar').dataset.criar = criar ? '1' : '';
  $('entrar-msg').textContent = criar ? t('Create the user and password for this camera.') : '';
  $('entrar-msg').hidden = !criar;
  $('e-bt').textContent = t(criar ? 'Create' : 'Sign in');
  $('e-pass2-l').hidden = !criar; $('e-pass2').required = criar;
  $('e-pass').autocomplete = criar ? 'new-password' : 'current-password';
  $('e-user').focus();
}
$('form-entrar').onsubmit = async ev => {
  ev.preventDefault();
  const u = $('e-user').value.trim(), p = $('e-pass').value, erro = $('e-erro');
  erro.textContent = '';
  if (!/^[A-Za-z0-9._-]{1,32}$/.test(u)) { erro.textContent = t('Wrong user or password.'); return; }
  const ha1 = md5(u + ':' + REALM + ':' + p), bt = $('e-bt');
  bt.disabled = true; bt.classList.add('carregando');
  try {
    if ($('entrar').dataset.criar) {
      if (p !== $('e-pass2').value) { erro.textContent = t('The passwords are different.'); return; }
      await api('setup', { user: u, ha1, keep: $('e-lembrar').checked ? 1 : 0 });
    } else await api('login', { user: u, proof: md5(ha1 + ':' + nonce), keep: $('e-lembrar').checked ? 1 : 0 });
    $('e-pass').value = $('e-pass2').value = '';
    await carregar();
  } catch (e) {
    erro.textContent = e.message || t('Wrong user or password.');
    api('state').catch(() => {}); // fresh nonce
  } finally { bt.disabled = false; bt.classList.remove('carregando'); }
};
$('sair').onclick = () => api('logout', { x: 1 }).finally(() => location.reload());

// ---------- pages ----------
document.querySelectorAll('.cat').forEach(b => b.onclick = () => {
  document.querySelectorAll('.cat').forEach(x => x.removeAttribute('aria-current'));
  b.setAttribute('aria-current', 'page');
  document.querySelectorAll('.pagina').forEach(p => p.classList.toggle('on', p.id === 'p-' + b.dataset.p));
  if (b.dataset.p === 'sistema') lerLog();
  if (b.dataset.p === 'gravacao') lerGravacoes();
  abrirMenu(false);
});
function abrirMenu(sim) { if (sim) scrollTo(0, 0);   // in the home screen app the page scrolls and the bar with it: the menu opens under the bar
  $('menu').classList.toggle('aberto', sim); $('abre-menu').setAttribute('aria-expanded', sim); }
$('abre-menu').onclick = () => abrirMenu(!$('menu').classList.contains('aberto'));
document.addEventListener('click', e => { if (!e.target.closest('#menu, #abre-menu')) abrirMenu(false); });
document.addEventListener('keydown', e => { if (e.key === 'Escape') abrirMenu(false); });

function duracao(s) {
  const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60);
  return (d ? d + 'd ' : '') + (d || h ? h + 'h ' : '') + m + 'min';
}
const tamanho = kb => kb >= 1048576 ? new Intl.NumberFormat(document.documentElement.lang, { maximumFractionDigits: 1 }).format(kb / 1048576) + ' GB' : Math.round(kb / 1024) + ' MB';

function mostrar(j) {
  tirarSplash();
  estado = j;
  $('entrar').hidden = true; $('sistema').hidden = false;
  $('b-nome').textContent = j.name || '';
  $('s-noite').textContent = t(j.ir === 'night' ? 'Night' : 'Day');
  document.body.style.setProperty('--luz', { blue: '#3d8bff', orange: '#ff9a1f' }[j.led] || '#14171d');
  $('s-wifi').textContent = j.ssid ? j.ssid + (j.signal ? ' - ' + t('Signal {1}%', j.signal) : '') : t('Not connected');
  $('s-ip').textContent = j.ip || '';
  $('s-hora').textContent = $('h-agora').textContent = j.time || '';
  $('s-ligada').textContent = duracao(j.uptime || 0);
  $('s-cartao').textContent = j.card_total ? t('{1} of {2} used', tamanho(j.card_used), tamanho(j.card_total)) : '';
  $('m-url').value = j.cfg.MD_URL || ''; $('m-ha').value = j.cfg.MD_HA || ''; $('m-ultimo').textContent = j.md_last || t('None yet');
  $('s-cpu').textContent = j.cpu == null ? '' : t('{1}% in use', j.cpu);
  $('s-mem').textContent = j.mem_total ? t('{1} of {2} used', tamanho(j.mem_used), tamanho(j.mem_total)) : '';
  const box = $('enderecos'); box.replaceChildren();
  [['Main stream', 'high', '1920x1080'], ['Light stream', 'low', j.cfg.LOW || '960x540']].forEach(([nome, p, res]) => {
    const url = 'rtsp://' + location.hostname + '/' + p, c = document.createElement('div'), s = document.createElement('span'), code = document.createElement('code'), b = document.createElement('button');
    c.className = 'acesso'; s.textContent = t(nome) + ' - ' + res; code.textContent = url;
    b.className = 'mini'; b.type = 'button'; b.dataset.dica = t('Copy'); b.setAttribute('aria-label', t('Copy'));
    b.innerHTML = '<svg class="i"><use href="#i-copy"/></svg>';
    b.onclick = () => navigator.clipboard.writeText(url).then(() => aviso(t('Copied.')), () => aviso(url));
    c.append(s, code, b); box.append(c);
  });
  // settings
  document.querySelectorAll('.faixa').forEach(f => { f.value = j.cfg[f.dataset.k] ?? f.max / 2; pintar(f); });
  document.querySelectorAll('.chave').forEach(c => c.setAttribute('aria-checked', (j.cfg[c.dataset.k] ?? (c.dataset.k === 'OSD' ? '1' : '0')) === '1'));
  document.querySelectorAll('select[data-k]').forEach(s => { s.value = j.cfg[s.dataset.k] || s.options[0].value; });
  $('w-ssid').value = j.cfg.WIFI_SSID || ''; $('w-nome').value = j.cfg.HOSTNAME || '';
  const tz = j.cfg.TZ || 'UTC0';   // a zone written by hand in config.txt still shows
  if (![...$('h-tz').options].some(o => o.value === tz)) $('h-tz').append(new Option(tz, tz));
  $('h-tz').value = tz;
  document.querySelectorAll('select.campo').forEach(s => s.atualizar?.()); horario(); $('h-ntp').value = j.cfg.NTP || '';
  $('sobre-ver').textContent = VERSION;
  $('sobre-cam').textContent = [MODELOS[j.model] || j.model, j.stock && t('Xiaomi firmware {1}', j.stock)].filter(Boolean).join(' - ');
  if (document.activeElement !== $('s-user') && !$('modal-usuario').open) $('s-user').value = j.user || '';   // never over what is being typed
  $('ssh-alterar-l').hidden = !j.ssh_pass;
  ['NET_IP', 'NET_MASK', 'NET_GW', 'NET_DNS', 'PROXY'].forEach(k => { $('n-' + k).value = j.cfg[k] || ''; });
  modoRede();
}
function modoRede() { const fixo = $('n-modo').value === 'manual'; document.querySelectorAll('.so-fixo').forEach(l => { l.hidden = !fixo; }); $('n-NET_IP').required = $('n-NET_MASK').required = fixo; }
// right after a restart the camera can miss the first answers: try again quietly before showing an error
async function carregar(vez = 0) {
  try { const j = await api('state'); if (j.auth) mostrar(j); }
  catch (e) {
    if (!e.message) return;
    if (vez < 4) { await new Promise(r => setTimeout(r, 3000)); return carregar(vez + 1); }
    if ($('splash')) mostrarEntrar({}); falha(e);   // no answer on opening: the sign-in screen, never a stuck splash
  }
}
$('atualizar').onclick = () => carregar();

function pintar(f) { f.nextElementSibling.value = f.value; f.style.setProperty('--p', f.value / f.max * 100); }
const salvar = obj => api('set', obj).then(j => { aviso(t('Saved.')); mostrar(j); }).catch(e => { falha(e); carregar(); });
document.querySelectorAll('.faixa').forEach(f => {
  f.oninput = () => pintar(f);
  f.onchange = () => salvar({ [f.dataset.k]: f.value });
});
document.querySelectorAll('.chave').forEach(c => c.onclick = () => {
  const v = c.getAttribute('aria-checked') === 'true' ? '0' : '1';
  if (c.dataset.k === 'SSH' && v === '1' && !estado.ssh_pass) { senhaSsh(true); return; }   // first time: create the password, then it turns on
  c.setAttribute('aria-checked', v === '1');
  salvar(c.dataset.k === 'MD' ? { MD: v, MD_LANG: DIC === PT ? 'pt' : 'en' } : { [c.dataset.k]: v });   // the notice goes out in the page's language
});
document.querySelectorAll('select[data-k]:not([data-junto])').forEach(s => s.onchange = () => salvar({ [s.dataset.k]: s.value }));

// Wi-Fi
$('procurar').onclick = async () => {
  const tb = $('redes'); $('redes-painel').hidden = false; tb.innerHTML = '<tr><td class="fraco"></td></tr>'; tb.querySelector('td').textContent = t('Searching...');
  try {
    const j = await api('scan'); tb.replaceChildren();
    if (!j.nets.length) { tb.innerHTML = '<tr><td class="fraco"></td></tr>'; tb.querySelector('td').textContent = t('No network found.'); return; }
    j.nets.forEach(n => {
      const tr = document.createElement('tr'), a = document.createElement('td'), b = document.createElement('td'), c = document.createElement('td'), bt = document.createElement('button');
      a.textContent = n.ssid; b.className = 'fraco'; b.textContent = t('Signal {1}%', n.signal); c.className = 'fim-col';
      bt.className = 'botao calmo'; bt.type = 'button'; bt.textContent = t('Use'); bt.onclick = () => { $('w-ssid').value = n.ssid; $('w-pass').focus(); };
      c.append(bt); tr.append(a, b, c); tb.append(tr);
    });
  } catch (e) { $('redes-painel').hidden = true; falha(e); }
};
$('form-wifi').onsubmit = async ev => {
  ev.preventDefault();
  const ssid = $('w-ssid').value, pass = $('w-pass').value;
  if (!semAspas(ssid) || !semAspas(pass)) { aviso('" \\', true); return; }
  if (!await confirmar(t('Save the Wi-Fi and restart the camera? If the data is wrong, put wifi.txt on the card to fix it.'))) return;
  const o = { WIFI_SSID: ssid, WIFI_PASS: pass };
  try { await api('set', o); await api('action', { do: 'reboot' }); aviso(t('The camera is restarting. Wait 1 minute.')); } catch (e) { falha(e); }
};

// fields save by themselves when they lose focus with a new value
$('w-nome').onchange = e => { if (e.target.reportValidity()) salvar({ HOSTNAME: e.target.value.trim() }); };
// network: applied at boot, so saving restarts the camera
$('n-modo').addEventListener('change', modoRede);
$('form-rede').onsubmit = async ev => {
  ev.preventDefault();
  if (!await confirmar(t('Save the network and restart the camera? If the camera does not come back, remove the card, delete the NET_ lines from xiaofang/config.txt and put the card back.'))) return;
  const o = { NET_MODE: $('n-modo').value, PROXY: $('n-PROXY').value.trim() };
  if (o.NET_MODE === 'manual') ['NET_IP', 'NET_MASK', 'NET_GW', 'NET_DNS'].forEach(k => { o[k] = $('n-' + k).value.trim(); });
  try { await api('set', o); await api('action', { do: 'reboot' }); aviso(t('The camera is restarting. Wait 1 minute.')); } catch (e) { falha(e); }
};
// SSH password: only the MD5 crypt leaves the page
function senhaSsh(ligar) {
  const f = $('form-ssh'); f.dataset.ligar = ligar ? '1' : '';
  $('ssh-ok').textContent = t(ligar ? 'Turn on' : 'Save');
  $('ssh-titulo').textContent = t(ligar ? 'Create the SSH password' : 'Change the SSH password');
  $('modal-ssh').showModal(); $('ssh-pass').focus();
}
function fecharSsh() { $('modal-ssh').close(); $('ssh-pass').value = $('ssh-pass2').value = ''; }
$('ssh-alterar').onclick = () => senhaSsh(false);
$('ssh-cancelar').onclick = fecharSsh;
$('form-ssh').onsubmit = async ev => {
  ev.preventDefault();
  if ($('ssh-pass').value !== $('ssh-pass2').value) { aviso(t('The passwords are different.'), true); return; }
  const sal = [...crypto.getRandomValues(new Uint8Array(8))].map(x => './0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz'[x & 63]).join('');
  const o = { SSH_HASH: md5crypt($('ssh-pass').value, sal) }; if (ev.target.dataset.ligar) o.SSH = '1';
  const bt = $('ssh-ok'); bt.disabled = true; bt.classList.add('carregando');   // the first start makes the host key: several seconds
  try { const j = await api('set', o); fecharSsh(); aviso(t('Password set.')); mostrar(j); } catch (e) { falha(e); }
  finally { bt.disabled = false; bt.classList.remove('carregando'); }
};

// date and time: fixed offsets in POSIX form (the sign is inverted in POSIX)
// shortcut: no daylight saving rules, add named zones if someone needs them
for (let h = -12; h <= 14; h++) {
  const o = document.createElement('option'), hh = String(Math.abs(h)).padStart(2, '0'), s = h < 0 ? '-' : '+';
  o.value = h === 0 ? 'UTC0' : `<${s}${hh}>${-h}`; o.textContent = h === 0 ? 'UTC' : `UTC${s}${hh}:00`; $('h-tz').append(o);
}
document.querySelectorAll('select.hora').forEach(s => { for (let h = 0; h < 24; h++) s.add(new Option(String(h).padStart(2, '0') + ':00', h)); });
document.querySelectorAll('select.campo').forEach(escolha);
$('h-tz').onchange = () => salvar({ TZ: $('h-tz').value });
$('h-ntp').onchange = () => salvar({ NTP: $('h-ntp').value.trim() });
$('m-ha').onchange = () => salvar({ MD_HA: $('m-ha').value.trim() });
$('m-url').onchange = () => salvar({ MD_URL: $('m-url').value.trim().replace(/\/+$/, ''), MD_LANG: DIC === PT ? 'pt' : 'en' });
$('h-pc').onclick = () => api('time', { local: new Date(Date.now() - new Date().getTimezoneOffset() * 60000).toISOString().slice(0, 19).replace('T', ' ') }).then(j => { aviso(t('Clock set.')); mostrar(j); }).catch(falha);

// password
function fecharSenha() { $('modal-senha').close(); $('form-senha').reset(); }
// the digest hash carries the user name, so a new name needs the password to rebuild it
$('s-user').onchange = () => {
  const u = $('s-user'); u.value = u.value.trim();
  if (u.value === estado.user) return;
  if (!u.checkValidity()) { u.value = estado.user || ''; aviso(t('Invalid value.'), true); return; }
  $('modal-usuario').showModal(); $('u-senha').focus();
};
function fecharUsuario() { $('modal-usuario').close(); $('form-usuario').reset(); $('s-user').value = estado.user || ''; }
$('usuario-cancelar').onclick = fecharUsuario;
$('form-usuario').onsubmit = async ev => {
  ev.preventDefault();
  const u = $('s-user').value, p = $('u-senha').value;
  try {
    const { nonce: n } = await api('nonce');
    await api('password', { user: u, ha1: md5(u + ':' + REALM + ':' + p), proof: md5(md5(estado.user + ':' + REALM + ':' + p) + ':' + n) });
    estado.user = u; fecharUsuario(); aviso(t('Saved.')); carregar();
  } catch (e) { falha(e); }
};
$('senha-abrir').onclick = () => { $('modal-senha').showModal(); $('s-atual').focus(); };
$('senha-cancelar').onclick = fecharSenha;
// about and update
const MODELOS = { 'isa.camera.isc5': 'XiaoFang iSC5' };
// the native file field inside the label opens the picker: script clicks on a hidden field are refused by some browsers
$('arquivo').onchange = async () => {
  const f = $('arquivo').files[0]; $('arquivo').value = '';
  if (!f) return;
  const passo = (txt, pct) => {   // pct: number = real progress, null = no end known
    $('atu-txt').textContent = txt; $('atu-barra').classList.toggle('sem-fim', pct == null);
    $('atu-barra').style.setProperty('--p', pct ?? 0); $('atu-pct').textContent = pct == null ? '' : pct + '%';
  };
  const msg = (txt, ruim) => { $('atu-msg').textContent = txt; $('atu-msg').classList.toggle('ruim', !!ruim); };
  msg(''); $('atu-fechar').hidden = true; passo(t('Sending the update'), 0); $('atualizando').showModal();
  try {
    // XMLHttpRequest: fetch has no upload progress
    const j = await new Promise((ok, erro) => {
      const x = new XMLHttpRequest(); x.open('POST', 'cgi-bin/api?update'); x.setRequestHeader('X-XF', '1'); x.timeout = 120000;
      x.upload.onprogress = e => { if (e.lengthComputable) passo(e.loaded < e.total ? t('Sending the update') : t('Installing'), e.loaded < e.total ? Math.round(e.loaded * 100 / e.total) : null); };
      x.onload = () => { let r = {}; try { r = JSON.parse(x.responseText); } catch {} x.status === 200 && !r.error ? ok(r) : erro(new Error(r.error ? t(r.error) : t('The camera did not answer.'))); };
      x.onerror = x.ontimeout = () => erro(new Error(t('The camera did not answer.')));
      x.send(f);
    });
    passo(t('Restarting the camera'), null); msg(t('Package installed.'));
    // back when it answers again after having gone away, or after 3 minutes in any case
    const fim = Date.now() + 180000; let caiu = false;
    await new Promise(r => setTimeout(r, 10000));
    while (Date.now() < fim) {
      try {
        const r = await fetch('cgi-bin/api?state', { headers: { 'X-XF': '1' }, credentials: 'same-origin', signal: AbortSignal.timeout(3000) });
        if (caiu && r.status) { const v = (await r.json().catch(() => ({}))).version; passo(t('Updated'), 100); msg(v ? t('Version {1}', v) : ''); break; }
      } catch { caiu = true; msg(t('Waiting for the camera...')); }
      await new Promise(r => setTimeout(r, 3000));
    }
    if (Date.now() >= fim) msg(t('The camera took too long. Reloading the page.'), true);
    await new Promise(r => setTimeout(r, 2000));
    location.reload();
  } catch (e) { passo(t('Update failed'), 0); msg(e.message, true); $('atu-fechar').hidden = false; $('atu-fechar').focus(); }
};
$('atu-fechar').onclick = () => $('atualizando').close();
$('atualizando').oncancel = e => e.preventDefault();   // Esc must not hide it mid-update
$('form-senha').onsubmit = async ev => {
  ev.preventDefault();
  const u = estado.user, nova = $('s-nova').value;
  if (nova !== $('s-nova2').value) { aviso(t('The passwords are different.'), true); return; }
  try {
    const { nonce: n } = await api('nonce');
    const velho = md5(estado.user + ':' + REALM + ':' + $('s-atual').value);
    await api('password', { user: u, ha1: md5(u + ':' + REALM + ':' + nova), proof: md5(velho + ':' + n) });
    fecharSenha(); aviso(t('Password changed.')); carregar();
  } catch (e) { falha(e); }
};

// system
document.querySelectorAll('[data-acao]').forEach(b => b.onclick = async () => {
  if (b.dataset.acao === 'reboot' && !await confirmar(t('Restart the camera now?'))) return;
  try { await api('action', { do: b.dataset.acao }); aviso(t({ reboot: 'The camera is restarting. Wait 1 minute.', mdtest: 'Notice sent.' }[b.dataset.acao] || 'Video restarted.')); } catch (e) { falha(e); }
});
// ---------- recording: the pieces on the card, newest first ----------
function horario() { const v = document.querySelector('select[data-k="REC"]').value === 'schedule'; $('g-de').hidden = $('g-ate').hidden = !v; }
document.querySelector('select[data-k="REC"]').addEventListener('change', horario);
let lendoGravacoes = false, gravacoes = [], quantas = 10;
// Newest 10 first, more on request; a day and an hour filter the list (names are YYYY-MM-DD_HH-MM-SS.mp4)
function listarGravacoes() {
  const dia = $('g-dia').value, hora = $('g-hora').value;
  const achadas = gravacoes.filter(r => (!dia || r.n.startsWith(dia)) && (!hora || r.n.slice(11, 13) === hora));
  const lista = $('g-lista'); lista.replaceChildren();
  if (!achadas.length) { const l = document.createElement('div'); l.className = 'linha'; l.innerHTML = '<span class="val"></span>'; l.firstChild.textContent = t('None yet'); lista.append(l); }
  for (const r of achadas.slice(0, quantas)) {
    const [d, h] = r.n.slice(0, 16).split('_'), [, mes, dia] = d.split('-');
    const l = document.createElement('div'); l.className = 'linha';
    l.innerHTML = '<span class="rot"></span><span class="val"></span><a class="mini" download><svg class="i"><use href="#i-save"/></svg></a>';
    l.children[0].textContent = dia + '/' + mes + ' ' + h.replace('-', ':');
    l.children[1].textContent = tamanho(Math.round(r.s / 1024));
    l.children[2].href = 'cgi-bin/api?rec&f=' + r.n; l.children[2].dataset.dica = t('Download'); l.children[2].setAttribute('aria-label', t('Download'));
    lista.append(l);
  }
  $('g-mais-l').hidden = achadas.length <= quantas;
}
$('g-dia').addEventListener('change', () => { quantas = 10; listarGravacoes(); });
$('g-hora').addEventListener('change', () => { quantas = 10; listarGravacoes(); });
$('g-mais').addEventListener('click', () => { quantas += 10; listarGravacoes(); });
function lerGravacoes() {
  if (lendoGravacoes) return;   // one at a time: piled-up requests froze the camera
  lendoGravacoes = true;
  api('recs').finally(() => { lendoGravacoes = false; }).then(j => {
    $('g-livre').textContent = tamanho(j.free);
    gravacoes = j.recs; quantas = 10; listarGravacoes();
  }).catch(falha);
}
$('g-atualizar').onclick = lerGravacoes;

function lerLog() { api('log').then(j => { $('log').textContent = j.log; }).catch(falha); }
$('log-bt').onclick = lerLog;

carregar();
setInterval(() => { if (!$('sistema').hidden && !document.hidden) carregar(); }, 15000);
