import { notFound } from "next/navigation";
import { RegionStudy } from "./Study";
export const dynamic="force-dynamic";
export default async function Page() {if(process.env.GEOGRAPHY_ENABLED!=="true")notFound();return <RegionStudy />;}
