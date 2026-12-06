'use server';
import {api} from '../../admin/lib';
import {redirect} from 'next/navigation';
const valid=s=>/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(s);
export async function respond(f){const token=String(f.get('token')||''),guest=String(f.get('guest')||''),attendance=String(f.get('attendance')||''),message=String(f.get('message')||'').trim();if(!valid(token)||!valid(guest))redirect('/');let ok=false;if(['attending','declined'].includes(attendance)&&message.length<=1000){try{const r=await api('/rest/v1/rpc/submit_invitation_guest',{method:'POST',body:{p_token:token,p_guest:guest,p_attendance:attendance,p_message:message}});ok=r.ok&&await r.json()===true;}catch{}}redirect('/u/'+token+'?g='+guest+'&status='+(ok?'saved':'failed')+'#rsvp');}