import 'server-only';
import {cookies} from 'next/headers';
import {redirect} from 'next/navigation';
export const COOKIE='undangan_admin_session';
export async function api(path,{token,method='GET',body,headers={}}={}){const url=process.env.NEXT_PUBLIC_SUPABASE_URL;const key=process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY;if(!url||!key)throw Error('Database configuration unavailable');return fetch(new URL(path,url),{method,headers:{apikey:key,...(token?{Authorization:'Bearer '+token}:{}),...(body?{'Content-Type':'application/json'}:{}),...headers},...(body?{body:JSON.stringify(body)}:{}),cache:'no-store',signal:AbortSignal.timeout(8000)});}
export async function adminSession(token){if(!token)return null;try{const u=await api('/auth/v1/user',{token});if(!u.ok)return null;const user=await u.json();const m=await api('/rest/v1/admin_members?select=user_id&user_id=eq.'+encodeURIComponent(user.id),{token});if(!m.ok||!(await m.json()).length)return null;return {token,user};}catch{return null;}}
export async function requireAdmin(){const session=await adminSession((await cookies()).get(COOKIE)?.value);if(!session)redirect('/admin/login');return session;}
export async function rows(token,table,query='select=*'){const r=await api('/rest/v1/'+table+'?'+query,{token});if(!r.ok)throw Error('Database query failed');return r.json();}
export async function count(token,table,filter=''){const r=await api('/rest/v1/'+table+'?select='+ (table==='profiles'?'id':'id')+'&limit=1'+filter,{token,headers:{Prefer:'count=exact'}});if(!r.ok)throw Error('Count failed');const n=r.headers.get('content-range')?.split('/').pop();if(!n||!/^\d+$/.test(n))throw Error('Count unavailable');return Number(n);}
