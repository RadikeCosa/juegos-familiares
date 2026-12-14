import {execFileSync} from 'node:child_process';
import {readFileSync,readdirSync} from 'node:fs';
const name=`geography-test-${process.pid}`;
function run(args,input){return execFileSync('docker',args,{input,encoding:'utf8',stdio:['pipe','pipe','pipe']});}
function sql(input){return run(['exec','-i',name,'psql','-U','postgres','-d','geography_test','-Xq','-v','ON_ERROR_STOP=1'],input);}
let created=false;
try{
 run(['run','--rm','-d','--name',name,'--label','com.juegos.geography-test=true','-e','POSTGRES_PASSWORD=local-geography-test','-e','POSTGRES_DB=geography_test','postgres:18']);created=true;
 for(let i=0;;i++){try{sql('select 1;');break;}catch(e){if(i===39)throw e;await new Promise(r=>setTimeout(r,500));}}
 sql(`create schema auth;create schema extensions;create role anon;create role authenticated;create table auth.users(id uuid primary key);create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;`);
 sql(readFileSync('supabase/migrations/20260814122000_create_groups_players.sql','utf8'));
 const migration=readdirSync('supabase/migrations').find(x=>x.endsWith('_geography_south_america.sql'));
 sql(readFileSync(`supabase/migrations/${migration}`,'utf8'));
 sql(readFileSync('supabase/tests/geography.sql','utf8'));
 console.log('PASS Geography migration, isolation, privacy, grading, retry and error review in disposable PostgreSQL 18.');
}catch(e){console.error(e.stderr?.toString()||e.message);process.exitCode=1;}
finally{if(created)run(['stop',name]);}
