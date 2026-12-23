// Simple item icons for the mock-ups (no crossguards, no X or cross shapes).
const ICON = {
	blade: (c) => `<svg class="ic" viewBox="0 0 30 30"><path d="M22 4 L26 4 L26 8 L11 23 L7 19 Z" fill="${c}" opacity=".9"/><circle cx="6.5" cy="23.5" r="3" fill="#8a6a2a"/></svg>`,
	bow: (c) => `<svg class="ic" viewBox="0 0 30 30"><path d="M8 3 Q26 15 8 27" fill="none" stroke="${c}" stroke-width="2.6"/><line x1="8" y1="3" x2="8" y2="27" stroke="#ddd" stroke-width=".8"/></svg>`,
	staff: (c) => `<svg class="ic" viewBox="0 0 30 30"><line x1="9" y1="27" x2="20" y2="8" stroke="#9a7a45" stroke-width="2.4"/><circle cx="21" cy="7" r="4.5" fill="${c}"/></svg>`,
	ore: (c) => `<svg class="ic" viewBox="0 0 30 30"><path d="M6 20 L10 9 L19 6 L25 13 L22 23 L11 25 Z" fill="${c}"/><path d="M10 9 L15 15 L25 13 M15 15 L11 25" stroke="rgba(0,0,0,.35)" fill="none"/></svg>`,
	ingot: (c) => `<svg class="ic" viewBox="0 0 30 30"><path d="M4 21 L9 11 L26 11 L21 21 Z" fill="${c}"/><path d="M9 11 L21 21" stroke="rgba(255,255,255,.15)"/></svg>`,
	potion: (c) => `<svg class="ic" viewBox="0 0 30 30"><rect x="12" y="4" width="6" height="7" fill="#b9a780"/><circle cx="15" cy="19" r="8" fill="${c}"/><circle cx="12" cy="16" r="2" fill="rgba(255,255,255,.5)"/></svg>`,
	crystal: (c) => `<svg class="ic" viewBox="0 0 30 30"><path d="M15 3 L22 13 L15 27 L8 13 Z" fill="${c}"/><path d="M8 13 L22 13" stroke="rgba(255,255,255,.3)"/></svg>`,
	pelt: (c) => `<svg class="ic" viewBox="0 0 30 30"><path d="M7 8 Q15 4 23 8 L24 22 Q15 27 6 22 Z" fill="${c}"/></svg>`,
	scroll: (c) => `<svg class="ic" viewBox="0 0 30 30"><rect x="7" y="6" width="16" height="18" fill="${c}"/><line x1="10" y1="11" x2="20" y2="11" stroke="#5a4a2a"/><line x1="10" y1="15" x2="20" y2="15" stroke="#5a4a2a"/><line x1="10" y1="19" x2="17" y2="19" stroke="#5a4a2a"/></svg>`,
	seed: (c) => `<svg class="ic" viewBox="0 0 30 30"><ellipse cx="15" cy="16" rx="7" ry="9" fill="${c}"/></svg>`,
};
function slot(icon, color, rarity, opts = {}) {
	const border = { common: 'var(--common)', uncommon: 'var(--uncommon)', rare: 'var(--rare)', epic: 'var(--epic)' }[rarity] || 'rgba(122,102,58,.6)';
	return `<div class="slot ${opts.changed ? 'changed' : ''}" style="${opts.changed ? '' : `border-color:${border}`}">
		${opts.changed ? '<div class="chg">CHANGED</div>' : ''}
		${ICON[icon](color)}${opts.en ? `<div class="en">+${opts.en}</div>` : ''}${opts.ct ? `<div class="ct">${opts.ct}</div>` : ''}</div>`;
}
function empty() { return '<div class="slot empty"></div>'; }
