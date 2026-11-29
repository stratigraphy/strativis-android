// Direct / F-Droid / Web / iOS edition (overridden in src/play/assets/www/edition.js for Google Play)
export const PLAY_STORE = false;
export const SUPPORT_URL = 'https://paypal.me/stratigraphy1';
export const SUPPORT_MENU_TEXT = '\u2665 Support Strativis (donate)';
export const ABOUT_FOOT_TEXT = 'About and donations';
export function editionSupportBlock() {
  return `<p><b>Strativis is free.</b> No adverts, no account, no data leaves your phone.
      If it helps your fieldwork or your publications, you can support its development with a donation.</p>
    <a class="sup-btn" href="${SUPPORT_URL}">\u2665 Donate with PayPal</a>
    <p class="hint">paypal.me/stratigraphy1</p>`;
}
