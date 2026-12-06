'use client';
import {useFormStatus} from 'react-dom';
export default function PendingButton({children,pendingLabel='Memproses…',...props}){const {pending}=useFormStatus();return <button {...props} type="submit" disabled={pending||props.disabled} aria-busy={pending}>{pending?pendingLabel:children}</button>}