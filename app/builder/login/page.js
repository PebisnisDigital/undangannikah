import {uuid} from '../lib';
import {safeNext} from '../navigation';
import LoginForm from './form';
import '../builder.css';
export const dynamic='force-dynamic';
export default async function Login({searchParams}){const p=await searchParams;return <div className="b-login"><article><a className="b-brand" href="/">UNDANGAN DIGITAL</a><h1>Mulai ceritamu.</h1><p>Masuk atau daftar untuk membuat dan menyimpan undangan.</p>{p.status&&<p role="status" className="b-notice">{p.status==='verify'?'Jika akun baru berhasil dibuat, cek email untuk konfirmasi sebelum masuk.':p.status==='invalid'?'Gunakan email valid dan password minimal 8 karakter.':'Tidak berhasil masuk atau daftar. Periksa akun dan konfirmasi email.'}</p>}<LoginForm template={uuid(p.template||'')?p.template:''} next={safeNext(p.next)} initialMode={p.mode==='register'?'register':'login'}/><a className="b-brand" href="/templates">Lihat katalog desain</a><small>Draft pribadi · Pembayaran belum dibuka.</small></article></div>}