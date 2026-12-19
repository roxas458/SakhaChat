const MAX_PHOTO_LEN = 250000; // ~200 КБ base64
function validatePhoto(photo) {
  if (!photo) return { ok: true, value: '' };
  const s = String(photo).trim();
  if (s === '') return { ok: true, value: '' };
  if (!/^data:image\/(?:png|jpeg|webp|gif);base64,[A-Za-z0-9+/]+={0,2}$/i.test(s)) return { ok: false, error: 'Некорректный формат фото' };
  if (s.length > MAX_PHOTO_LEN) return { ok: false, error: 'Фото слишком большое (макс. ~200 КБ)' };
  return { ok: true, value: s };
}

// Валидация голосового (base64 data URL)
const MAX_VOICE_LEN = 700000; // ~500 КБ base64
function validateVoice(voice) {
  if (!voice) return { ok: true, value: '' };
  const s = String(voice).trim();
  if (s === '') return { ok: true, value: '' };
  if (!/^data:audio\/(?:webm|ogg|mp4|mpeg|wav|x-wav|aac|m4a|x-m4a)(?:;codecs=[a-z0-9.,-]+)?;base64,[A-Za-z0-9+/]+={0,2}$/i.test(s)) return { ok: false, error: 'Некорректный формат голосового' };
  if (s.length > MAX_VOICE_LEN) return { ok: false, error: 'Голосовое слишком большое (макс. ~500 КБ)' };
  return { ok: true, value: s };
}


module.exports={validatePhoto,validateVoice};
