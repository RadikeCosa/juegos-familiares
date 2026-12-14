import {notFound} from "next/navigation";
import {countries} from "../../../lib/geography/content";
import {CountryStudy} from "../Study";
export const dynamic="force-dynamic";
export default async function Page({params}:{params:Promise<{country:string}>}){if(process.env.GEOGRAPHY_ENABLED!=="true")notFound();const id=(await params).country;const country=countries.find(c=>c.id===id);if(!country)notFound();return <CountryStudy country={country!}/>;}
