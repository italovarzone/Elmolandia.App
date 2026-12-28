import { SOUNDS, MONSTER_VOICE, AMBIENCE, OGG_SAMPLES, SAMPLE_NAMES } from './src/sfx';
import { Music } from './src/music';
import { SONGS } from './src/songs';

const SR = 44100;
const bufs = new Map<string, AudioBuffer>();
const tmp = new OfflineAudioContext(2, SR, SR);

async function load(name: string, url: string) {
  if (bufs.has(name)) return bufs.get(name)!;
  const r = await fetch(url);
  const b = await tmp.decodeAudioData(await r.arrayBuffer());
  bufs.set(name, b);
  return b;
}

async function loadAll() {
  await Promise.all([...SAMPLE_NAMES].map((n) => load(n, `/sons/${n}.${OGG_SAMPLES.has(n) ? 'ogg' : 'wav'}`)));
}

function wav(buf: AudioBuffer, len: number, mono: boolean): string {
  const ch = mono ? 1 : buf.numberOfChannels;
  const data = new DataView(new ArrayBuffer(44 + len * ch * 2));
  const w = (o: number, s: string) => [...s].forEach((c, i) => data.setUint8(o + i, c.charCodeAt(0)));
  w(0, 'RIFF'); data.setUint32(4, 36 + len * ch * 2, true); w(8, 'WAVE'); w(12, 'fmt ');
  data.setUint32(16, 16, true); data.setUint16(20, 1, true); data.setUint16(22, ch, true);
  data.setUint32(24, SR, true); data.setUint32(28, SR * ch * 2, true); data.setUint16(32, ch * 2, true); data.setUint16(34, 16, true);
  w(36, 'data'); data.setUint32(40, len * ch * 2, true);
  const chans = Array.from({ length: buf.numberOfChannels }, (_, i) => buf.getChannelData(i));
  let o = 44;
  for (let i = 0; i < len; i++) {
    for (let c = 0; c < ch; c++) {
      let v = mono ? chans.reduce((a, d) => a + d[i], 0) / chans.length : chans[c][i];
      v = Math.max(-1, Math.min(1, v));
      data.setInt16(o, v * 32767, true);
      o += 2;
    }
  }
  const bytes = new Uint8Array(data.buffer);
  let s = '';
  for (let i = 0; i < bytes.length; i += 0x8000) s += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  return btoa(s);
}

function trimLen(buf: AudioBuffer): number {
  let last = 0;
  for (let c = 0; c < buf.numberOfChannels; c++) {
    const d = buf.getChannelData(c);
    for (let i = d.length - 1; i > last; i--) if (Math.abs(d[i]) > 2e-4) { last = i; break; }
  }
  return Math.min(buf.length, last + Math.floor(SR * 0.02));
}

// efeito completo (camadas gravadas + sintetizado), uma variação
async function renderSfx(id: string, variant: number): Promise<string> {
  const def = (SOUNDS as any)[id];
  const ctx = new OfflineAudioContext(1, SR * 3.5, SR);
  const out = ctx.createGain();
  out.connect(ctx.destination);
  const p = 1 + (variant === 0 ? 0 : (variant === 1 ? -0.035 : 0.035));
  const t = 0.002;
  for (const layer of def.layers ?? []) {
    const b = bufs.get(layer.s[(variant + Math.floor(Math.random() * layer.s.length)) % layer.s.length]);
    if (!b) continue;
    const src = ctx.createBufferSource();
    src.buffer = b;
    src.playbackRate.value = (layer.rate ?? 1) * p;
    const g = ctx.createGain();
    g.gain.value = layer.vol ?? 1;
    src.connect(g).connect(out);
    src.start(t + (layer.at ?? 0));
  }
  def.synth?.({ ctx, out, t, p });
  const buf = await ctx.startRendering();
  return wav(buf, trimLen(buf), true);
}

// a voz de um monstro (arquivo cru, uma por arquivo)
async function renderVoice(name: string): Promise<string> {
  const b = bufs.get(name)!;
  return wav(b, b.length, true);
}

// música da região: as 32 barras da forma A B A' B, com a cauda da reverberação dobrada no começo (loop sem emenda)
async function renderSong(id: string): Promise<string> {
  const song = (SONGS as any)[id];
  const m: any = new Music();
  const beat = 60 / song.bpm;
  const barLen = beat * 4;
  const total = barLen * 32;
  const tail = 4;
  const ctx = new OfflineAudioContext(2, Math.ceil((total + tail) * SR), SR);
  const gain = ctx.createGain();
  const dry = ctx.createGain();
  dry.gain.value = 0.8;
  gain.connect(dry).connect(ctx.destination);
  const wet = ctx.createGain();
  wet.gain.value = ['gruta', 'pantano', 'mar', 'lua', 'sombra', 'noite'].includes(id) ? 0.75 : 0.45;
  gain.connect(wet).connect(m.room(ctx, ctx.destination));
  const form = [
    { part: song.a, lead: true, doubled: false },
    { part: song.b, lead: true, doubled: false },
    { part: song.a, lead: true, doubled: true },
    { part: song.b, lead: false, doubled: false },
  ];
  for (let bar = 0; bar < 32; bar++) {
    const s = form[Math.floor(bar / 8)];
    m.scheduleBar(ctx, gain, song, s.part, bar % 8, 0.02 + bar * barLen, beat, s.lead, s.doubled);
  }
  const buf = await ctx.startRendering();
  const len = Math.floor(total * SR);
  for (let c = 0; c < buf.numberOfChannels; c++) {
    const d = buf.getChannelData(c);
    for (let i = len; i < buf.length; i++) d[i - len] += d[i];
  }
  // normaliza com folga
  let peak = 0;
  for (let c = 0; c < buf.numberOfChannels; c++) for (const v of buf.getChannelData(c)) peak = Math.max(peak, Math.abs(v));
  const k = peak > 0.9 ? 0.9 / peak : 1;
  if (k !== 1) for (let c = 0; c < buf.numberOfChannels; c++) { const d = buf.getChannelData(c); for (let i = 0; i < d.length; i++) d[i] *= k; }
  return JSON.stringify({ wav: wav(buf, len, false), peak });
}

function echoNode(ctx: BaseAudioContext, bus: AudioNode): AudioNode {
  const delay = ctx.createDelay(1);
  delay.delayTime.value = 0.32;
  const feedback = ctx.createGain();
  feedback.gain.value = 0.42;
  const damp = ctx.createBiquadFilter();
  damp.type = 'lowpass';
  damp.frequency.value = 1800;
  delay.connect(damp).connect(feedback).connect(delay);
  damp.connect(bus);
  return delay;
}

// base contínua de um ambiente, já com a velocidade e o filtro dela
async function renderBed(theme: string, i: number): Promise<string> {
  const bed = (AMBIENCE as any)[theme].beds[i];
  const b = await load(bed.file, `/sons/ambiente/${bed.file}`);
  const rate = bed.rate ?? 1;
  const len = Math.floor((b.duration / rate) * SR);
  const ctx = new OfflineAudioContext(b.numberOfChannels, len, SR);
  const src = ctx.createBufferSource();
  src.buffer = b;
  src.loop = true;
  src.playbackRate.value = rate;
  let node: AudioNode = src;
  if (bed.filter) {
    const f = ctx.createBiquadFilter();
    f.type = bed.filter[0];
    f.frequency.value = bed.filter[1];
    node = node.connect(f);
  }
  node.connect(ctx.destination);
  src.start(0);
  const buf = await ctx.startRendering();
  // emenda suave: cruza o último meio segundo com o começo
  const x = Math.floor(SR * 0.5);
  for (let c = 0; c < buf.numberOfChannels; c++) {
    const d = buf.getChannelData(c);
    for (let k = 0; k < x; k++) {
      const a = k / x;
      d[k] = d[k] * a + d[len - x + k] * (1 - a);
    }
  }
  return wav(buf, len - x, true);
}

// um som solto do ambiente (variação com velocidade sorteada e eco das cavernas)
async function renderEvent(theme: string, i: number): Promise<string> {
  const amb = (AMBIENCE as any)[theme];
  const ev = amb.events[i];
  const ctx = new OfflineAudioContext(1, SR * 9, SR);
  const gain = ctx.createGain();
  gain.gain.value = 1;
  gain.connect(ctx.destination);
  if (ev.echo && amb.echo) gain.connect(echoNode(ctx, ctx.destination));
  const [r0, r1] = ev.rate ?? [1, 1];
  const rate = r0 + Math.random() * (r1 - r0);
  if (ev.files) {
    const f = ev.files[Math.floor(Math.random() * ev.files.length)];
    const b = f.includes('.') ? await load(f, `/sons/ambiente/${f}`) : bufs.get(f)!;
    const src = ctx.createBufferSource();
    src.buffer = b;
    src.playbackRate.value = rate;
    src.connect(gain);
    const len = Math.min(b.duration / rate, 6);
    gain.gain.setValueAtTime(0, 0);
    const soft = Math.min(0.05, len / 10);
    gain.gain.linearRampToValueAtTime(1, soft);
    gain.gain.setValueAtTime(1, Math.max(soft, len < 0.8 ? len * 0.6 : len - 0.8));
    gain.gain.linearRampToValueAtTime(0, len);
    src.start(0, b.duration > 8 ? Math.random() * (b.duration - 6) : 0, len * rate);
  }
  ev.synth?.({ ctx, out: gain, t: 0.01, p: rate });
  const buf = await ctx.startRendering();
  return wav(buf, trimLen(buf), true);
}

const manifest = {
  sounds: Object.fromEntries(Object.entries(SOUNDS).map(([k, d]: any) => [k, d.gap ?? 20])),
  voices: MONSTER_VOICE,
  ambience: Object.fromEntries(Object.entries(AMBIENCE).map(([k, a]: any) => [k, {
    beds: a.beds.map((b: any) => b.vol),
    events: a.events.map((e: any) => ({ every: e.every, vol: e.vol })),
  }])),
  songs: Object.keys(SONGS),
};

(window as any).R = { loadAll, renderSfx, renderVoice, renderSong, renderBed, renderEvent, manifest };
