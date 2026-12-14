import { GeographyAccess } from "../../Access";
import { notFound } from "next/navigation";
import { GeographyFrame } from "../../Study";
import { GeographyPlay } from "../../Game";
export const dynamic="force-dynamic";
export default async function Page({params}:{params:Promise<{attempt:string}>}) {if(process.env.GEOGRAPHY_ENABLED!=="true")notFound();return <GeographyFrame><GeographyAccess><GeographyPlay id={(await params).attempt} /></GeographyAccess></GeographyFrame>;}
