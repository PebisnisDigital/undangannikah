import {design} from './design';
export const scenes=['botanical','deco','letter','coast','mountain','mosque','lattice','lantern','palace','garden','storybook','celestial','film','city','balloon','rain','ribbon','island'];
export const layouts=['arch','editorial','ticket','portrait','split','frame'];
export const motions=['float','drift','pulse','orbit'];
export const interactions=['chapters','journey','cards'];
export function variant(config){return !!config?.scene&&scenes.includes(config.scene);}
export function variantDesign(config){return {...design(config),scene:scenes.includes(config?.scene)?config.scene:'garden',layout:layouts.includes(config?.layout)?config.layout:'arch',motion:motions.includes(config?.motion)?config.motion:'float',interaction:interactions.includes(config?.interaction)?config.interaction:'chapters'};}
