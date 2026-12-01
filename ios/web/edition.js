// iOS (App Store) edition of the web app. The iOS build copies this file over www/edition.js
// (see postBuildScripts in ios/project.yml): no external payment link and no link to another
// app store (App Store Review Guidelines 3.1.1 and 5.6).
export const PLAY_STORE = false;
export const SUPPORT_URL = '';
export const SUPPORT_MENU_TEXT = '';
export const ABOUT_FOOT_TEXT = 'About';
export const RATE_URL = '';
export const RATE_MENU_TEXT = '';
export const RATE_LABEL = '';
export function editionSupportBlock() {
  return `<p><b>Strativis is free.</b> No adverts, no account, no data leaves your phone.</p>`;
}
