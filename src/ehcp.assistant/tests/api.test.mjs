import {test} from 'node:test';
import assert from 'node:assert/strict';
import {recordPath,getEmail} from '../src/api.mjs';
test('matches repository route',()=>assert.equal(recordPath('ehcp-team-shared-1','spec-email-002'),'/api/mailboxes/ehcp-team-shared-1/emails/spec-email-002'));
test('encodes safe identifiers',()=>assert.equal(recordPath('mailbox','a+b='),'/api/mailboxes/mailbox/emails/a%2Bb%3D'));
test('rejects invalid keys',()=>{for(const id of ['','a/b','a\\b','a?b','a#b','..','\n']) assert.throws(()=>recordPath('mailbox',id));});
test('reads API response and handles missing record',async()=>{const old=globalThis.fetch;try {globalThis.fetch=async()=>new Response(JSON.stringify({id:'spec-email-002',status:'Processed',children:[]}));assert.equal((await getEmail('mailbox','spec-email-002')).status,'Processed');globalThis.fetch=async()=>new Response('',{status:404});await assert.rejects(getEmail('mailbox','missing'),/No email record/);}finally{globalThis.fetch=old;}});
