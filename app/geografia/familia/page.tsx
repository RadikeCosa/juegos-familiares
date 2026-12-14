import { GeographyAccess } from "../Access";
import { notFound } from "next/navigation";
import { GeographyFrame } from "../Study";
import GeographyFamily from "./FamilyBoard";
export const dynamic="force-dynamic";
export default async function Page() {if(process.env.GEOGRAPHY_ENABLED!=="true")notFound();return <GeographyFrame><GeographyAccess><GeographyFamily /></GeographyAccess></GeographyFrame>;}
