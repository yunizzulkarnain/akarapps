/**
 * AkarCash Gmail inbox (Google Apps Script, in the owner's main Gmail).
 *
 * Every hour: emails with the Gmail label "AkarCash" that were not sent yet
 * go to the AkarCash Worker (POST /inbox/push) with their PDF attachments and
 * Gmail's own sender checks (DKIM/DMARC). Then they get the label
 * "AkarCash-sent". Nothing is opened, no links are followed; the phone shows
 * them in AkarCash's Inbox to check and confirm.
 *
 * Setup (once):
 *  1. script.google.com > New project. Paste this file as Code.gs.
 *     Project Settings > tick "Show appsscript.json"; paste appsscript.json.
 *  2. Run setup(). Allow access. The log shows a "client ID" (not a secret):
 *     send it to the developer, who adds it to the Worker.
 *  3. Run setup() again: it signs in and turns on the hourly run.
 */

const WORKER = 'https://akarcash-api.xntr.workers.dev';
const LABEL = 'AkarCash';
const SENT_LABEL = 'AkarCash-sent';
const PER_RUN = 15;

function setup() {
  const token = ScriptApp.getIdentityToken();
  const claims = JSON.parse(Utilities.newBlob(
    Utilities.base64DecodeWebSafe(token.split('.')[1] + '==')).getDataAsString());
  Logger.log('client ID: ' + claims.aud);
  try {
    login_();
  } catch (e) {
    Logger.log('Not accepted yet: ' + e.message + '\nSend the client ID above, then run setup() again.');
    return;
  }
  ScriptApp.getProjectTriggers().forEach((t) => ScriptApp.deleteTrigger(t));
  ScriptApp.newTrigger('run').timeBased().everyHours(1).create();
  GmailApp.getUserLabelByName(SENT_LABEL) || GmailApp.createLabel(SENT_LABEL);
  Logger.log('Signed in. Hourly run is on. Running once now...');
  run();
}

function login_() {
  const r = UrlFetchApp.fetch(WORKER + '/auth/google', {
    method: 'post', contentType: 'application/json', muteHttpExceptions: true,
    payload: JSON.stringify({ idToken: ScriptApp.getIdentityToken(), device: 'Gmail Apps Script' }),
  });
  if (r.getResponseCode() !== 200) throw new Error(r.getContentText());
  const token = JSON.parse(r.getContentText()).token;
  PropertiesService.getUserProperties().setProperty('token', token);
  return token;
}

function post_(path, body) {
  const props = PropertiesService.getUserProperties();
  for (let attempt = 0; attempt < 2; attempt++) {
    const token = props.getProperty('token') || login_();
    const r = UrlFetchApp.fetch(WORKER + path, {
      method: 'post', contentType: 'application/json', muteHttpExceptions: true,
      headers: { Authorization: 'Bearer ' + token },
      payload: JSON.stringify(body),
    });
    if (r.getResponseCode() === 401) { props.deleteProperty('token'); continue; }
    if (r.getResponseCode() !== 200) throw new Error(path + ': ' + r.getContentText());
    return JSON.parse(r.getContentText());
  }
  throw new Error('cannot sign in');
}

function run() {
  const sent = GmailApp.getUserLabelByName(SENT_LABEL) || GmailApp.createLabel(SENT_LABEL);
  const threads = GmailApp.search('label:' + LABEL + ' -label:' + SENT_LABEL, 0, PER_RUN);
  for (const thread of threads) {
    for (const msg of thread.getMessages()) {
      const files = msg.getAttachments({ includeInlineImages: false })
        .filter((a) => /pdf/i.test(a.getContentType()) || /\.pdf$/i.test(a.getName()))
        .map((a) => ({
          name: a.getName(), type: a.getContentType(),
          data: Utilities.base64Encode(a.getBytes()),
        }));
      const res = post_('/inbox/push', {
        id: msg.getId(),
        date: msg.getDate().getTime(),
        from: msg.getFrom(),
        subject: msg.getSubject(),
        auth: authOf_(msg.getRawContent()),
        body: msg.getPlainBody().slice(0, 30000),
        files: files,
      });
      Logger.log(msg.getSubject() + ' -> ' + res.trust);
    }
    thread.addLabel(sent);
  }
}

/** Gmail's sender checks, from the message headers. */
function authOf_(raw) {
  const head = raw.split(/\r?\n\r?\n/)[0].replace(/\r?\n[ \t]+/g, ' ');
  const lines = head.split(/\r?\n/);
  const parse = (text) => {
    const out = { dmarc: '', dkim: [] };
    if (!text) return out;
    const dm = text.match(/dmarc=(\w+)/);
    if (dm) out.dmarc = dm[1].toLowerCase();
    const re = /dkim=pass[^;]*?header\.(?:i|d)=@?([A-Za-z0-9.-]+)/g;
    let m;
    while ((m = re.exec(text))) out.dkim.push(m[1].toLowerCase());
    return out;
  };
  // The newest Gmail result is the first such header.
  const top = lines.find((l) => /^Authentication-Results:\s*mx\.google\.com/i.test(l));
  const arc = (top || '').match(/arc=(\w+)/);
  // The first hop (for mail forwarded by another Gmail account).
  // Only trusted if that hop was sealed by Google itself (anyone can add an
  // ARC header claiming "mx.google.com"; only Google can sign as google.com).
  const seal1 = lines.find((l) => /^ARC-Seal:\s*i=1;/i.test(l)) || '';
  const arc1 = /\bd=google\.com\b/i.test(seal1)
    ? lines.find((l) => /^ARC-Authentication-Results:\s*i=1;\s*mx\.google\.com/i.test(l))
    : '';
  const out = parse(top);
  out.arc = arc ? arc[1].toLowerCase() : '';
  out.arc1 = parse(arc1);
  return out;
}
