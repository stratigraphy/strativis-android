// Direct / F-Droid / Web edition. Google Play: src/play/assets/www/edition.js.
// iOS (App Store): ios/web/edition.js, copied over this file when the iOS app is built.
export const PLAY_STORE = false;
export const SUPPORT_URL = 'https://paypal.me/stratigraphy1';
export const SUPPORT_MENU_TEXT = '\u2665 Support Strativis (donate)';
export const ABOUT_FOOT_TEXT = 'About and donations';
// no store rating link outside Google Play
export const RATE_URL = '';
export const RATE_MENU_TEXT = '';
export const RATE_LABEL = '';
export function editionSupportBlock() {
  return `<p><b>Strativis is free.</b> No adverts, no account, no data leaves your phone.
      If it helps your fieldwork or your publications, you can support its development with a donation.</p>
    <a class="sup-btn" href="${SUPPORT_URL}">\u2665 Donate with PayPal</a>
    <p class="hint">paypal.me/stratigraphy1</p>`;
}
