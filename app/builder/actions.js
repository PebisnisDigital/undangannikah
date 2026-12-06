'use server';
import {cookies} from 'next/headers';
import {redirect} from 'next/navigation';
import {api,rows} from '../admin/lib';
import {requireCustomer,COOKIE,storage,uuid,photoPath} from './lib';
const val=(f,k,n)=>String(f.get(k)||'').trim().slice(0,n);
export async function signIn(f){let session=null;try{const r=await api('/auth/v1/token?grant_type=password',{method:'POST',body:{email:val(f,'email',254),password:String(f.get('password')||'').slice(0,1024)}});if(r.ok){const j=await r.json();if(j.user?.email_confirmed_at&&j.access_token)session=j;}}catch{}if(!session)redirect('/builder/login?status=error');(await cookies()).set(COOKIE,session.access_token,{httpOnly:true,secure:process.env.NODE_ENV==='production',sameSite:'strict',path:'/',maxAge:Math.min(session.expires_in||3600,3600)});redirect('/builder');}
export async function signUp(f){const email=val(f,'email',254),password=String(f.get('password')||'').slice(0,1024);if(!email.includes('@')||password.length<8)redirect('/builder/login?status=invalid');let ok=false;try{const r=await api('/auth/v1/signup?redirect_to='+encodeURIComponent('https://undangan-digital-blond-six.vercel.app/builder/login'),{method:'POST',body:{email,password}});ok=r.ok;}catch{}redirect('/builder/login?status='+(ok?'verify':'error'));}
export async function signOut(){const jar=await cookies();const token=jar.get(COOKIE)?.value;if(token)try{await api('/auth/v1/logout?scope=local',{token,method:'POST'});}catch{}jar.delete(COOKIE);redirect('/builder/login');}
export async function saveDraft(f){const {token,user}=await requireCustomer();const id=val(f,'id',36);const template=val(f,'template',36);const bride=val(f,'bride',60),groom=val(f,'groom',60),date=val(f,'date',10),time=val(f,'time',5),venue=val(f,'venue',200),story=val(f,'story',1500),map=val(f,'map',500);const back='/builder'+(uuid(id)?'?edit='+id:'');const fail=s=>back+(back.includes('?')?'&':'?')+'status='+s;
if((id&&!uuid(id))||!uuid(template)||!bride||!groom||!/^\d{4}-\d{2}-\d{2}$/.test(date)||!/^\d{2}:\d{2}$/.test(time)||!venue)redirect(fail('invalid'));
if(map){try{const u=new URL(map);if(u.protocol!=='https:')throw Error();}catch{redirect(fail('invalid'));}}
let old=null,uploaded='',savedId='',error='failed';try{const t=await rows(token,'templates','select=id&id=eq.'+template+'&is_active=eq.true');if(!t.length)throw Error('template');
if(id){const a=await rows(token,'invitations','select=id,event_data&id=eq.'+id+'&owner_id=eq.'+user.id);old=a[0];if(!old)throw Error('owner');}
let photo=photoPath(old?.event_data?.photo,user.id)?old.event_data.photo:'';
const file=f.get('photo');if(file&&typeof file==='object'&&file.size>0){const ext={'image/jpeg':'jpg','image/png':'png','image/webp':'webp'}[file.type];if(!ext||file.size>700000){error='photo';throw Error('photo');}const b=new Uint8Array(await file.arrayBuffer());const valid=ext==='jpg'?b[0]===255&&b[1]===216&&b[2]===255:ext==='png'?b[0]===137&&b[1]===80&&b[2]===78&&b[3]===71:b[0]===82&&b[1]===73&&b[2]===70&&b[3]===70&&b[8]===87&&b[9]===69&&b[10]===66&&b[11]===80;if(!valid){error='photo';throw Error('photo');}uploaded=user.id+'/'+crypto.randomUUID()+'.'+ext;const r=await storage('invitation-photos/'+uploaded,token,{method:'POST',headers:{'Content-Type':file.type},body:b});if(!r.ok)throw Error('upload');photo=uploaded;}
const body={template_id:template,title:bride+' & '+groom,event_data:{bride,groom,date,time,venue,story,map,photo}};
if(!id){body.owner_id=user.id;body.slug='draft-'+crypto.randomUUID();}
const r=await api('/rest/v1/invitations'+(id?'?id=eq.'+id+'&owner_id=eq.'+user.id:''),{token,method:id?'PATCH':'POST',body,headers:{Prefer:'return=representation'}});if(!r.ok)throw Error('save');const a=await r.json();if(!a[0]?.id)throw Error('save');savedId=a[0].id;
if(uploaded&&old?.event_data?.photo!==uploaded&&photoPath(old?.event_data?.photo,user.id))try{await storage('invitation-photos/'+old.event_data.photo,token,{method:'DELETE'});}catch{}
}catch{if(uploaded&&!savedId)try{await storage('invitation-photos/'+uploaded,token,{method:'DELETE'});}catch{}}
if(!savedId)redirect(fail(error));redirect('/builder?edit='+savedId+'&status=saved');}
