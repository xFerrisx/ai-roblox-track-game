p="v8/station.luau"
s=open(p).read()
marker="\t-- Full garage rebuild (Phase 5b): replace old geometry with a clean shell."
idx=s.index(marker)
end=s.index("\trebuildGarageTemplate(lotTemplateRight, 1)", idx)+len("\trebuildGarageTemplate(lotTemplateRight, 1)")
new=open("v8/screenshots/new_rebuild.luau").read()
s=s[:idx]+new+s[end:]
# remove preceding station build calls before the rebuild block
s=s.replace("\tbuildStationInTemplate(lotTemplateLeft, -1)\n\tbuildStationInTemplate(lotTemplateRight, 1)\n\n\t-- Full garage rebuild (Phase 5c)", "\t-- Full garage rebuild (Phase 5c)", 1)
open(p,"w").write(s)
print("done")