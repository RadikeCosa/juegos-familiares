import {createBrowserSupabaseClient} from "../supabase/browser-client";
export class GeographyError extends Error {constructor(message:string,public code?:string){super(message);}}
export async function geographyRequest<T>(path:string,body?:unknown,signal?:AbortSignal):Promise<T>{
 const client=createBrowserSupabaseClient();const parts=path.split('/');
 const action=path.endsWith('/familia')?'family':parts.includes('intentos')?(body?(parts.at(-1)==='intentos'?'create':parts.at(-1)==='respuestas'?'answer':'finish'):'read'):'progress';
 const data={...(body as Record<string,unknown>??{}),...(parts.includes('intentos')&&parts[4]?{attemptId:parts[4]}:{})};
 const result=await client.rpc('geography_action',{action,payload:data}).abortSignal(signal??new AbortController().signal);
 if(result.error&&['42501','28000'].includes(result.error.code))throw new GeographyError('Entrá a tu grupo desde Juegos Familiares para jugar y guardar tu avance.','ACCESS_REQUIRED');
 if(result.error)throw new GeographyError(result.error.message,result.error.code==='G0002'?'VERSION_CONFLICT':result.error.code);
 return result.data as T;
}
