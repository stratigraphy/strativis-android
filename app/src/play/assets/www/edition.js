// Google Play edition
export const PLAY_STORE = true;
export const SUPPORT_URL = '';
export const SUPPORT_MENU_TEXT = '';
export const ABOUT_FOOT_TEXT = 'About';
// the rating link (menu item and button in About)
export const RATE_URL = (window.AndroidBridge ? 'market://details?id=sedimentary.logs' : 'https://play.google.com/store/apps/details?id=sedimentary.logs');
export const RATE_MENU_TEXT = '\u2605 Rate Strativis';
export const RATE_LABEL = 'Rate on Google Play';
export function editionSupportBlock() {
  return `<p><b>Strativis is free.</b> No adverts, no account, no data leaves your phone.</p>`;
}
