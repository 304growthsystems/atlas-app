import Link from "next/link";
import { requireDirectMailAccess } from "@/components/application-shell/direct-mail-boundary";
import { ApplicationHeader } from "@/components/application-shell/application-header";
import { PageContainer } from "@/components/application-shell/page-container";
import { loadAdvertisers } from "@/lib/legacy-advertising-read-models";
import { getCurrentContext } from "@/lib/auth";
import { canManageFirstSlice } from "@/lib/security";
export default async function AdvertisersPage(){await requireDirectMailAccess();const[{membership},rows]=await Promise.all([getCurrentContext(),loadAdvertisers()]);const canManage=canManageFirstSlice(membership.role);return <><ApplicationHeader title="Advertisers" actions={canManage?[{label:"Add advertiser",variant:"primary",href:"/advertisers/new"}]:[]}/><PageContainer>{rows.length?<div className="grid gap-3">{rows.map(a=><Link href={`/advertisers/${a.id}`} key={a.id} className="rounded-xl border bg-white p-5 hover:border-red-400"><div className="flex justify-between"><h2 className="font-bold">{a.name}</h2><span className="rounded-full bg-slate-100 px-2 py-1 text-xs font-bold capitalize">{a.status}</span></div><p className="text-sm text-slate-500">{a.category}</p></Link>)}</div>:<div className="rounded-xl border bg-white p-8 text-center"><p>No advertisers yet.</p>{canManage&&<Link className="mt-3 inline-block text-red-700 underline" href="/advertisers/new">Create the first advertiser</Link>}</div>}</PageContainer></>}
