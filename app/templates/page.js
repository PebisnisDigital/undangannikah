import {rows} from '../admin/lib';
import Gallery from './gallery';
import './gallery.css';
export const dynamic='force-dynamic';
export default async function Templates(){let list=[],error=false;try{list=await rows(undefined,'templates','select=id,slug,name,category,config&is_active=eq.true&order=name.asc');}catch{error=true;}return <Gallery list={list} error={error}/>;}