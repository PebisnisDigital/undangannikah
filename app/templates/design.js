import {colors,themes} from './themes';
export const ornaments={floral:'❋',star:'✦',moon:'☾',crown:'♔',heart:'♡',none:''};
export const renderers=['classic','chibi','cinematic','animated','interactive'];
export function design(config={}){const theme=themes.includes(config?.theme)?config.theme:'sage';const [bg,fg]=colors[theme];const islamic=['noor','emerald','desert'].includes(theme);const hex=(s,f)=>typeof s==='string'&&/^#[0-9a-f]{6}$/i.test(s)?s:f;const o=config?.ornament;return {renderer:renderers.includes(config?.renderer)?config.renderer:'classic',theme,bg:hex(config?.background,bg),fg:hex(config?.foreground,fg),font:config?.font==='sans'?'system-ui, sans-serif':'Georgia, serif',heading:typeof config?.heading==='string'&&config.heading.trim()?config.heading.slice(0,80):islamic?'BISMILLAHIRRAHMANIRRAHIM':'THE WEDDING OF',ornament:Object.hasOwn(ornaments,o)?ornaments[o]:islamic?'☾':theme==='midnight'?'✦':theme==='gold'?'♔':theme==='rose'?'❀':'❋'};}

export const rendererNames={classic:'Classic 2D',chibi:'Chibi 3D Style',cinematic:'Cinematic',animated:'Animated',interactive:'Interactive'};
