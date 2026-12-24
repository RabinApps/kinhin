/**
 * What release snapshots use in place of actions.ts (next.config.ts aliases it). A static export can't hold a server
 * action, and a plain function can't be handed to the form, so there is none. A snapshot's /contact is a copy of the
 * latest page, and its form answers that it couldn't send.
 */
export const sendContact = undefined
