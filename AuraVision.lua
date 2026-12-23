local _,P=...
local db
local icon="Interface\\AddOns\\AuraVision\\Logo.tga"
local function fill(f,layer,inset,r,g,b,a)
 local t=f:CreateTexture(nil,layer)
 t:SetPoint("TOPLEFT",f,"TOPLEFT",inset,-inset)
 t:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-inset,inset)
 t:SetColorTexture(r,g,b,a or 1)
 return t
end
local function surface(f,x,y,width,height,r,g,b)
 local s=CreateFrame("Frame",nil,f)
 s:SetPoint("TOPLEFT",x,y)
 s:SetSize(width,height)
 fill(s,"BACKGROUND",0,.35,.27,.15)
 fill(s,"BORDER",1,r,g,b)
 return s
end
local function label(f,x,y,s)
 local t=f:CreateFontString(nil,"OVERLAY","GameFontHighlight")
 t:SetPoint("TOPLEFT",x,y)
 t:SetText(s)
 return t
end
local function button(f,x,y,w,s,fn)
 local b=CreateFrame("Button",nil,f)
 b.edge=fill(b,"BACKGROUND",0,.47,.35,.18)
 b.face=fill(b,"BORDER",1,.16,.12,.08)
 b:SetNormalFontObject("GameFontNormalSmall")
 b:SetHighlightFontObject("GameFontHighlightSmall")
 b:SetDisabledFontObject("GameFontDisableSmall")
 b:SetPushedTextOffset(0,-1)
 fill(b,"HIGHLIGHT",1,1,.72,.28,.18)
 b:SetSize(w,24)
 b:SetPoint("TOPLEFT",x,y)
 b:SetText(s)
 b:SetScript("OnClick",fn)
 return b
end
local function picture(f,size)
 local t=f:CreateTexture(nil,"ARTWORK")
 t:SetSize(size,size)
 t:SetPoint("LEFT")
 t:SetTexCoord(.07,.93,.07,.93)
 return t
end
local function spell(id)
 if not id then return end
 if C_Spell and C_Spell.GetSpellInfo then
  local s=C_Spell.GetSpellInfo(id)
  if s then return s.name,s.iconID end
 elseif GetSpellInfo then
  local n,_,i=GetSpellInfo(id)
  return n,i
 end
end
local combat,restricted=false,false
local function secret(v)
 return issecretvalue and issecretvalue(v)
end
local function mine(unit,i,all)
 local filter=unit=="player" and "HELPFUL" or all and "HARMFUL" or "HARMFUL|PLAYER"
 if C_Secrets and C_Secrets.ShouldUnitAuraIndexBeSecret and C_Secrets.ShouldUnitAuraIndexBeSecret(unit,i,filter) then restricted=true return false end
 local ok,a=pcall(C_UnitAuras.GetAuraDataByIndex,unit,i,filter)
 if not ok then restricted=true return end
 if secret(a) or (a and (secret(a.sourceUnit) or secret(a.name) or secret(a.spellId) or secret(a.duration) or secret(a.expirationTime) or secret(a.icon))) then restricted=true return false end
 if unit=="player" then return a end
 if a and a.sourceUnit and a.sourceUnit~="player" and not UnitIsUnit(a.sourceUnit,"player") then return false end
 if a and all and not a.sourceUnit then return false end
 return a
end
-- Only cache names for configured effects, never every spell seen in a fight.
local names=setmetatable({},{__mode="k"})
local function accepts(e,id,name)
 if e.bind then return e.bind==id end
 if (e.sid and e.sid==id) or e.name==name then return true end
 if not e.sid or not name then return false end
 local cached=names[e]
 if not cached or cached.id~=e.sid then
  local resolved=spell(e.sid)
  if not resolved then return false end
  cached={id=e.sid,name=resolved}
  names[e]=cached
 end
 return cached.name==name
end
local history,anonymous={},{}
local nextCleanup=0
local function current(create)
 local guid=UnitGUID and UnitGUID("target")
 if secret(guid) or not guid then return anonymous end
 if create and not history[guid] then history[guid]={} end
 return history[guid]
end
local function cleanHistory(now)
 if now<nextCleanup then return end
 nextCleanup=now+5
 for guid,effects in pairs(history) do
  for e,timer in pairs(effects) do
   if timer.expires<=now then effects[e]=nil end
  end
  if not next(effects) then history[guid]=nil end
 end
end
-- Breakable roots cannot be inferred from a cast timer.
local rootName
local function roots(e)
 if e.item then return false end
 if rootName==nil then rootName=spell(339) or false end
 return e.sid==339 or e.bind==339 or e.name==rootName or e.name=="Гнев деревьев" or e.name=="Entangling Roots"
end
local function rememberCast(id)
 if secret(id) or not id or not UnitExists("target") then return end
 local name=spell(id)
 for _,e in ipairs(db.list) do
  if not roots(e) and (accepts(e,id,name) or (not e.item and id==e.sid)) then
   local d=e.seconds or e.learned or (not e.item and 12)
   if d and d>0 then current(true)[e]={duration=d,expires=GetTime()+d,pending=GetTime()+.5} end
  end
 end
end
local function matches(a)
 for _,e in ipairs(db.list) do
  if accepts(e,a.spellId,a.name) then return true end
 end
end
local active,badges={},{}
local native,slots,managed=nil,{},{}
local function manualProc(e)
 local id=managed[e]
 if not id then return true end
 local slot=slots[(e.barPos and "FDB:" or "FD:")..id]
 if not slot or not slot.enabled then return true end
 -- Only supplement a definitely hidden slot. Restricted visibility belongs to WoW.
 local ok,shown=pcall(slot.button.IsShown,slot.button)
 return ok and not secret(shown) and shown==false
end
local fallbackVisible=false
local function needsPlayerScan()
 if fallbackVisible then return true end
 for _,e in ipairs(db.procs) do
  if e.minStacks or manualProc(e) then return true end
 end
 return false
end
local nativeError
local function lookup(fn,...)
 if not fn then return end
 local ok,a=pcall(fn,...)
 if ok and not secret(a) and type(a)=="table" then return a end
end
local function playerBuff(e)
 local api=C_UnitAuras
 local a
 if e.id then
  a=lookup(api.GetPlayerAuraBySpellID,e.id) or lookup(api.GetUnitAuraBySpellID,"player",e.id)
  if not a and e.name then
   local named=lookup(api.GetAuraDataBySpellName,"player",e.name,"HELPFUL")
   if named and not secret(named.spellId) and named.spellId==e.id then a=named end
  end
 else
  a=lookup(api.GetAuraDataBySpellName,"player",e.name,"HELPFUL")
 end
 if not a or secret(a.isHarmful) or a.isHarmful then return end
 local id,name=a.spellId,a.name
 if secret(id) or not id then id=e.id end
 if secret(name) or not name then name=e.name end
 if e.id and id~=e.id then return end
 local result={spellId=id,name=name}
 for _,key in ipairs({"icon","applications","expirationTime","duration"}) do
  if not secret(a[key]) then result[key]=a[key] end
 end
 if secret(a.applications) then result.unknownCount=true end
 return result
end
local updateThreshold
local function learnStacks(e,a)
 if e.stackable or not a or a.unknownCount or secret(a.applications) then return end
 if (a.applications or 0)>=2 then
  e.stackable=true
  e.stackConfirmed=true
  if updateThreshold then updateThreshold(e) end
 end
end
local retryAt,watchThreshold
local function scanPlayer(directOnly)
 local now=GetTime()
 local fallback=false
 retryAt=nil
 local nextActive={}
 local function record(a)
  if a and a.name and (not a.expirationTime or a.expirationTime==0 or a.expirationTime>GetTime()) then
   local id=a.spellId
   nextActive[a.name]=a
   if not id then return end
   nextActive[id]=a
  end
 end
 for _,e in ipairs(db.procs) do
  if not combat or e.minStacks or manualProc(e) or (not directOnly and not e.stackable) then
   record(playerBuff(e))
   local a=nextActive[e.id or e.name]
   if e.minStacks and (not a or a.unknownCount or a.applications==nil) then fallback=true end
  end
 end
 if not directOnly and (fallback or not combat or not (C_UnitAuras.GetPlayerAuraBySpellID or C_UnitAuras.GetUnitAuraBySpellID)) then
  for i=1,100 do
   local a=mine("player",i)
   if a==nil then break end
   if a and a.spellId then
    local prev=nextActive[a.spellId]
    if not prev or ((prev.unknownCount or prev.applications==nil) and not secret(a.applications) and a.applications~=nil) then record(a) end
   end
  end
 end
 for _,e in ipairs(db.procs) do
  local key=e.id or e.name
  local a=nextActive[key]
  learnStacks(e,a)
  if e.minStacks then
   local prior=active[key]
   if a and not a.unknownCount and not secret(a.applications) and (a.applications or 0)>0 then
    if a.applications>=e.minStacks then
     a={spellId=a.spellId,name=a.name,icon=a.icon,applications=a.applications,duration=a.duration,expirationTime=a.expirationTime}
     nextActive[key]=a
     if prior and prior.thresholdStart and prior.expirationTime==a.expirationTime then
      a.thresholdStart=prior.thresholdStart
     else a.thresholdStart=now end
    end
   elseif prior and prior.thresholdStart and
      (not prior.expirationTime or prior.expirationTime==0 or prior.expirationTime>now) then
    -- A stackable aura can briefly disappear or report zero during replacement.
    -- Never delay a known decrease below the threshold.
    local untilTime=prior.waitUntil or (now+.22)
    if now<untilTime then
     prior.waitUntil=untilTime
     nextActive[key]=prior
     retryAt=now+.025
    end
   end
  end
 end
 active=nextActive
end
local function stacks(a)
 if not a or a.unknownCount or secret(a.applications) then return "" end
 return (a.applications or 0)>0 and a.applications or ""
end
local function enough(e,a)
 if not e.minStacks then return true end
 if not a or a.unknownCount or secret(a.applications) then return false end
 return (a.applications or 0)>=e.minStacks
end
local testing=false
local function fontPath()
 if db.font==2 then return UNIT_NAME_FONT or STANDARD_TEXT_FONT end
 if db.font==3 then return DAMAGE_TEXT_FONT or STANDARD_TEXT_FONT end
 return STANDARD_TEXT_FONT
end
local function timerFont(t)
 t:SetFont(fontPath(),math.min(db.textSize+2,math.floor(db.iconSize*.52)),"OUTLINE")
end
local function styleCount(t)
 t:SetFont(fontPath(),db.countSize,"THICKOUTLINE")
 t:SetShown(not db.hideCounts)
 t:SetTextColor(1,1,1,1)
 t:SetShadowColor(0,0,0,1)
 t:SetShadowOffset(1,-1)
 t:SetWordWrap(false)
end
local function bar(parent)
 local b=CreateFrame("StatusBar",nil,parent)
 b:SetReverseFill(false)
 b:SetSize(206,18)
 b:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
 b:SetStatusBarColor(.98,.46,.17)
 local bg=b:CreateTexture(nil,"BACKGROUND")
 bg:SetPoint("TOPLEFT",-1,1)
 bg:SetPoint("BOTTOMRIGHT",1,-1)
 bg:SetColorTexture(.06,.03,.02,.94)
 b.pic=picture(b,18)
 b.pic:ClearAllPoints()
 b.pic:SetPoint("RIGHT",b,"LEFT",-3,0)
 b.title=label(b,3,-1,"")
 b.title:SetSize(164,16)
 b.title:SetWordWrap(false)
 b.title:SetJustifyH("LEFT")
 b.time=label(b,171,-1,"")
 b.time:SetSize(32,16)
 b.time:SetJustifyH("RIGHT")
 b.count=label(b,-51,-1,"")
 b.count:SetSize(31,22)
 b.count:SetJustifyH("RIGHT")
 for _,t in ipairs({b.title,b.time}) do t:SetFont(STANDARD_TEXT_FONT,12,"OUTLINE") end
 styleCount(b.count)
 return b
end

local panel=CreateFrame("Frame","AuraVisionPanel",UIParent)
panel:SetSize(240,100)
panel:SetMovable(true)
panel:SetClampedToScreen(true)
panel:RegisterForDrag("LeftButton")
panel:Hide()
local shade=panel:CreateTexture(nil,"BACKGROUND")
shade:SetAllPoints()
shade:SetColorTexture(.14,.46,.63,.85)
local caption=label(panel,9,-5,"Перетащите панель")
local bars={}
local grip=CreateFrame("Button","AuraVisionResize",panel)
grip:SetSize(20,20)
grip:SetPoint("BOTTOMRIGHT",-1,1)
grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
grip:RegisterForDrag("LeftButton")
local resizing
local function procSize() return db.iconSize end
-- Draw once above the spell artwork and below the countdown and stacks.
local function frameProcIcon(parent)
 local rim=parent:CreateTexture(nil,"ARTWORK",nil,2)
 rim:SetTexture("Interface\\AddOns\\AuraVision\\ProcFrame.tga")
 rim:SetPoint("TOPLEFT",parent,"TOPLEFT",-1,1)
 rim:SetPoint("BOTTOMRIGHT",parent,"BOTTOMRIGHT",1,-1)
end
-- Bar order is stored separately from target matching and proc icon order.
local function merged()
 local list,procs={},{}
 for _,e in ipairs(db.list) do list[#list+1]=e end
 for _,e in ipairs(db.procs) do if e.barPos then procs[#procs+1]=e end end
 table.sort(procs,function(a,b) return a.barPos<b.barPos end)
 for _,e in ipairs(procs) do table.insert(list,math.min(#list+1,e.barPos),e) end
 return list
end
local function saveOrder(list,omit)
 local dots={}
 local pos=0
 for _,e in ipairs(list) do
  if e~=omit then
   pos=pos+1
   if e.barPos then e.barPos=pos else dots[#dots+1]=e end
  end
 end
 db.list=dots
end
local function helpful(e)
 local id=e.bind or e.sid
 if not id then return false end
 if e.item and not e.bind then
  local info=(C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  if info then
   local _,_,_,_,_,kind,sub=info(e.id)
   if kind==0 and (sub==1 or sub==2 or sub==3) then return true end
  end
  if e.name:find("зелье") or e.name:find("Зелье") or e.name:find("Potion") then return true end
 end
 local good=(C_Spell and C_Spell.IsSpellHelpful) or IsHelpfulSpell
 local bad=(C_Spell and C_Spell.IsSpellHarmful) or IsHarmfulSpell
 if good then
  local ok,result=pcall(good,id)
  if ok and result then
   if bad then local valid,harm=pcall(bad,id) if valid and harm then return false end end
   return true
  end
 end
 return false
end
local function moveBuff(e,pos)
 local id=e.bind or e.sid
 if not id then return end
 for _,proc in ipairs(db.procs) do
  if proc.id==id then
   proc.selfBuff=true
   proc.barPos=proc.barPos or pos
   return proc
  end
 end
 if e.item then e.sourceItem=e.id end
 e.id,e.bind,e.item=id,nil,nil
 e.selfBuff,e.barPos=true,pos
 table.insert(db.procs,e)
 return e
end
local function migrateBuffs()
 local list=merged()
 local changed=false
 for i,e in ipairs(list) do
  if not e.barPos and helpful(e) then
   local buff=moveBuff(e,i)
   if buff~=e then list[i]=buff end
   changed=true
  end
 end
 if changed then
  local unique,seen={},{}
  for _,e in ipairs(list) do
   if not seen[e] then unique[#unique+1]=e seen[e]=true end
  end
  saveOrder(unique)
 end
end
local iconOrigin=CreateFrame("Frame",nil,UIParent)
iconOrigin:SetSize(1,1)
local function iconPoint(f,i)
 local step=procSize()+4
 local cols=math.max(1,math.floor((db.width+28)/step))
 f:SetPoint("BOTTOMLEFT",iconOrigin,"BOTTOMLEFT",31+((i-1)%cols)*step,math.floor((i-1)/cols)*step)
end
local function layoutBar(b)
 local h=db.rowHeight
 if b.layoutWidth==db.width and b.layoutHeight==h and b.layoutCount==db.countSize and b.font==db.font and b.textSize==db.textSize and b.hiddenName==db.hideNames then return end
 b.font,b.textSize,b.hiddenName=db.font,db.textSize,db.hideNames
 local size=math.min(db.textSize,h-2)
 local reserve=math.min(db.width-20,math.ceil(size*3.8))
 b.title:SetFont(fontPath(),size,"OUTLINE")
 b.title:SetShown(not db.hideNames)
 b.title:SetHeight(h)
 b.time:SetFont(fontPath(),size,"OUTLINE")
 b.time:SetSize(reserve,h)
 b.time:SetWordWrap(false)
 styleCount(b.count)
 b.layoutWidth,b.layoutHeight,b.layoutCount=db.width,h,db.countSize
 b:SetSize(db.width,h)
 b.pic:SetSize(math.min(h,22),math.min(h,22))
 b.title:ClearAllPoints()
 b.title:SetPoint("LEFT",b,"LEFT",3,0)
 b.count:ClearAllPoints()
 b.count:SetSize(32,db.countSize+6)
 b.count:SetPoint("RIGHT",b.pic,"LEFT",-3,0)
 b:SetWidth(db.width)
 b.title:SetWidth(db.width-reserve-10)
 b.time:ClearAllPoints()
 b.time:SetPoint("RIGHT",b,"RIGHT",-3,0)
end
-- Configure Blizzard's own aura buttons before combat. Their visibility and
-- text belong to the client, even while our target panel is hidden.
local function createContainer()
 local loadAddon=C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
 if loadAddon then pcall(loadAddon,"Blizzard_AuraContainer") end
 local c=CreateFrame("AuraContainer","AuraVisionPlayerAuras",UIParent,"CustomAuraContainerTemplate")
 assert(type(c.AddAuraSlot)=="function","AuraContainer недоступен")
 c:SetAllPoints(UIParent)
 c:SetFrameStrata("MEDIUM")
 c:SetUnit("player")
 c:SetEnabled(true)
 return c
end
local function prepareSlot(id,index,e,key)
 local slot=slots[key]
 if not slot then
  local b=native:AddAuraSlot(key,"HELPFUL",{candidateFilters={includeSpellIDs={[id]=true}}})
  if not b then b=native:GetAuraSlotFrame(key) end
  native:SetAuraSlotEnabled(key,false)
  slot={button=b,key=key}
  slots[key]=slot
 end
 local b=slot.button
 local size=procSize()
 if not slot.ready then
  b:EnableMouse(false)
  if e.barPos then
   local line=bar(b)
   line:SetPoint("TOPLEFT",b,"TOPLEFT")
   line:SetStatusBarColor(.12,.67,.68)
   line:EnableMouse(false)
   slot.line=line
   slot.origin=CreateFrame("Frame",nil,UIParent)
   slot.origin:SetSize(1,1)
   slot.count=line.count
   b:SetDurationBar(line,{direction=Enum.StatusBarTimerDirection.RemainingTime})
   b:SetDurationText(line.time)
   b:SetApplicationCount(line.count)
   b:SetIcon(line.pic)
  else
   local texture=b:CreateTexture(nil,"ARTWORK")
   texture:SetTexCoord(.07,.93,.07,.93)
   texture:SetAllPoints(b)
   b:SetIcon(texture)
   frameProcIcon(b)
   local timer=b:CreateFontString(nil,"OVERLAY","GameFontHighlight")
   slot.timer=timer
   timer:SetPoint("BOTTOM",b,"BOTTOM",0,2)
   b:SetDurationText(timer)
   local count=b:CreateFontString(nil,"OVERLAY","GameFontHighlight")
   slot.count=count
   styleCount(count)
   count:SetPoint("TOPRIGHT",b,"TOPRIGHT",3,6)
   b:SetApplicationCount(count)
  end
  slot.ready=true
 end
 if slot.line and slot.buffColor~=e.selfBuff then
  if e.selfBuff then slot.line:SetStatusBarColor(.16,.78,.34)
  else slot.line:SetStatusBarColor(.12,.67,.68) end
  slot.buffColor=e.selfBuff
 end
 if slot.font~=db.font or slot.textSize~=db.textSize or slot.hideNames~=db.hideNames or slot.size~=size then
  slot.font,slot.textSize,slot.hideNames=db.font,db.textSize,db.hideNames
  if slot.timer then timerFont(slot.timer) end
  if slot.line then layoutBar(slot.line) end
  styleCount(slot.count)
 end
 if slot.fontSize~=db.countSize or slot.hidden~=db.hideCounts then
  styleCount(slot.count)
  slot.count:SetHeight(db.countSize+6)
  slot.fontSize,slot.hidden=db.countSize,db.hideCounts
 end
 local position=e.barPos or index
 if slot.index~=position or slot.size~=size or slot.width~=db.width or slot.h~=db.rowHeight or slot.gap~=db.gap or slot.name~=e.name then
  b:ClearAllPoints()
  if slot.line then
   b:SetSize(db.width,db.rowHeight)
   b:SetPoint("BOTTOMLEFT",slot.origin,"BOTTOMLEFT",0,0)
   layoutBar(slot.line)
   slot.line.title:SetText(e.name)
  else
   b:SetSize(size,size)
   iconPoint(b,index)
  end
  slot.index,slot.size,slot.width=position,size,db.width
  slot.h,slot.gap,slot.name=db.rowHeight,db.gap,e.name
 end
 if not slot.enabled then native:SetAuraSlotEnabled(key,true) slot.enabled=true end
end
local function syncSlots()
 if combat or (InCombatLockdown and InCombatLockdown()) then return end
 if not native and #db.procs>0 and not nativeError then
  local ok,result=pcall(createContainer)
  if ok then native=result else nativeError=tostring(result) end
 end
 if not native then return end
 if native.opacity~=db.opacity then native:SetAlpha(db.opacity/100) native.opacity=db.opacity end
 local wanted={}
 managed={}
 -- Keep slots armed underneath the higher-strata edit preview. A fight
 -- may begin directly from edit mode, when reconfiguration is locked.
 local index=0
 for _,e in ipairs(db.procs) do
   if not e.barPos then index=index+1 end
   local a=active[e.name]
   if not e.id and a and a.spellId then e.learnedID=a.spellId end
   local id=e.id or e.learnedID
   if id and (e.barPos or not e.minStacks) then
    local key=(e.barPos and "FDB:" or "FD:")..id
    local ok,err=pcall(prepareSlot,id,index,e,key)
    if ok then wanted[key]=true managed[e]=id else nativeError=tostring(err) end
   end
 end
 for key,s in pairs(slots) do
  if s.enabled and not wanted[key] then
   if pcall(native.SetAuraSlotEnabled,native,s.key,false) then s.enabled=false end
  end
 end
end
local editing,manual,dragging=false,false,false
local function place()
 panel:ClearAllPoints()
 panel:SetPoint("TOP",UIParent,"CENTER",db.x or 0,db.y or 110)
end
local function stop()
 if not dragging then return end
 dragging=false
 panel:StopMovingOrSizing()
 local x,y=UIParent:GetCenter()
 db.x=panel:GetCenter()-x
 db.y=panel:GetTop()-y
 place()
end
panel:SetScript("OnDragStart",function()
 if editing then dragging=true panel:StartMoving() end
end)
panel:SetScript("OnDragStop",stop)
local function inEditor()
 return not combat and (manual or (EditModeManagerFrame and EditModeManagerFrame:IsShown()) or false)
end
local function updateTime(b,left)
 local seconds=left and math.floor(left) or ""
 if b.seconds~=seconds then
  b.seconds=seconds
  b.time:SetText(seconds)
 end
end
local function showProcs(edit,now)
 local k,index=0,0
 for _,e in ipairs(db.procs) do
  if not e.barPos then index=index+1 end
  local a=active[e.id or e.name]
  if not e.barPos and (edit or (manualProc(e) and a and enough(e,a) and (not a.expirationTime or a.expirationTime==0 or a.expirationTime>now))) then
   if not edit and managed[e] then fallbackVisible=true end
   k=k+1
   local p=badges[k]
   if not p then
    p=CreateFrame("Frame",nil,panel)
    badges[k]=p
    p:SetSize(34,34)
    p.pic=picture(p,34)
    frameProcIcon(p)
    p.time=label(p,0,-17,"")
    p.time:SetSize(34,16)
    p.time:SetFont(STANDARD_TEXT_FONT,14,"OUTLINE")
    p.count=label(p,3,7,"")
    p.count:SetJustifyH("RIGHT")
    styleCount(p.count)
   end
   p:ClearAllPoints()
   local size=procSize()
   p:SetSize(size,size)
   p.pic:SetSize(size,size)
   timerFont(p.time)
   p.time:SetSize(size,db.textSize+6)
   p.time:ClearAllPoints()
   p.time:SetPoint("BOTTOM",p,"BOTTOM",0,2)
   styleCount(p.count)
   p.count:SetSize(size,db.countSize+6)
   iconPoint(p,index)
   p.pic:SetTexture(a and a.icon or e.pic or 134400)
   local c=stacks(a)
   p.count:SetText(c)
   p.ends=a and a.expirationTime and a.expirationTime>0 and a.expirationTime or nil
   updateTime(p,edit and 12 or p.ends and math.ceil(p.ends-now))
   p:Show()
  end
 end
 for i=k+1,#badges do badges[i]:Hide() end
 return k
end
-- Record transitions only. Never stringify protected values or retain aura objects.
local function traceRow(slot,id,state,count,y)
 local log=P.account and P.account.barTrace
 if not log then return end
 local ok,v=pcall(slot.button.IsShown,slot.button)
 local shown="?"
 if ok and not secret(v) then shown=v and "on" or "off" end
 if slot.lastState==state and slot.lastShown==shown and slot.lastCount==count and slot.lastY==y then return end
 slot.lastState,slot.lastShown,slot.lastCount,slot.lastY=state,shown,count,y
 log[#log+1]=string.format("%.3f %s %s %s stacks=%s y=%d",GetTime(),tostring(id),state,shown,tostring(count),y)
 if #log>80 then table.remove(log,1) end
end
-- Nameplates are pooled. Anchor our own frame, never change the plate or its cast bar.
local w,comboTestUntil
local updateCombo,comboPlateEvent,checkComboPlate,comboArt
do
 local combo=CreateFrame("Frame","AuraVisionCombo",UIParent)
 combo:Hide()
 combo:EnableMouse(false)
 combo:SetFrameStrata("HIGH")
 combo.gems={}
 local anchor,token,spacing,offset,watch,elapsed=nil,nil,0,0,false,0
 local layoutDirty=true
 local sample,sampleHP,sampleSide
 local function samplePlate()
  -- Keep the test visible even with no target and a completely empty profile.
  if not sample then
   sample=CreateFrame("Frame","AuraVisionComboSample",UIParent)
   sample:SetSize(216,270)
   sample:SetClampedToScreen(true)
   sample:SetFrameStrata("MEDIUM")
   sample:EnableMouse(false)
   sampleHP=surface(sample,0,-94,216,21,.29,.49,.12)
   label(sampleHP,7,-4,"Тест • Здоровье цели")
   local cast=surface(sample,0,-120,216,17,.06,.05,.04)
   local bar=cast:CreateTexture(nil,"ARTWORK")
   bar:SetPoint("TOPLEFT",2,-2)
   bar:SetSize(132,13)
   bar:SetColorTexture(.74,.42,.09,1)
   label(cast,7,-2,"Огненный шар")
  end
  local x=w:GetCenter()
  local side=(x and x>UIParent:GetCenter()) and -1 or 1
  if sampleSide~=side then
   sampleSide=side
   sample:ClearAllPoints()
   sample:SetPoint(side==1 and "LEFT" or "RIGHT",w,side==1 and "RIGHT" or "LEFT",side*12,-80)
  end
  sample:Show()
  return sampleHP,216,28
 end
 local function hide()
  if sample then sample:Hide() end
  if not anchor then return end
  combo:ClearAllPoints()
  anchor,token=nil,nil
  combo:Hide()
 end
 -- Three columns (empty, charged, full) and six rows in a 256 x 512 atlas.
 comboArt=function(t,style,phase)
  t:SetTexCoord(phase/4,(phase+1)/4,(style-1)/8,style/8)
 end
 local function number(f,method)
  if not f or not f[method] then return end
  local ok,v=pcall(f[method],f)
  if ok and not secret(v) and type(v)=="number" then return v end
 end
 local function visible(f)
  return f and not (f.IsForbidden and f:IsForbidden()) and (not f.IsVisible or f:IsVisible())
 end
 local function plateLayout()
  if not C_NamePlate or not C_NamePlate.GetNamePlateForUnit then return end
  local plate=C_NamePlate.GetNamePlateForUnit("target")
  if not visible(plate) then return end
  local tp=plate.TPFrame
  local visual=tp and tp.visual
  local hp=visual and (visual.Healthbar or visual.healthbar)
  local cast=visual and (visual.Castbar or visual.castbar)
  local unit=plate.UnitFrame
  if not visible(hp) then
   local bars=unit and (unit.HealthBarsContainer or unit.healthBarsContainer)
   hp=unit and ((bars and bars.healthBar) or unit.healthBar or unit.HealthBar or bars)
   cast=unit and (unit.CastBarsContainer or unit.castBar or unit.CastBar)
   hp=hp or unit or plate
   if not visible(hp) then return end
  end
  local base=number(UIParent,"GetEffectiveScale") or 1
  local scale=(number(hp,"GetEffectiveScale") or base)/base
  local width=math.max(90,math.min(300,(number(hp,"GetWidth") or 130)*scale))
  -- Always leave the cast lane open, including between casts. GetBottom can
  -- be unavailable for protected frames, so keep a size-based minimum.
  local gap=width*.13
  if cast and not (cast.IsForbidden and cast:IsForbidden()) then
   local cs=(number(cast,"GetEffectiveScale") or base)/base
   local y1,y2=number(hp,"GetBottom"),number(cast,"GetBottom")
   local dy=y1 and y2 and y1*scale-y2*cs
   if dy and dy>0 and dy<width*.6 then gap=math.max(gap,dy+width*.02)
   else gap=math.max(gap,(number(cast,"GetHeight") or 0)*cs+width*.04) end
  end
  local u=plate.namePlateUnitToken or (unit and unit.unit)
  return hp,width,math.floor(gap+.5),not secret(u) and u or nil
 end
 local function positionCombo(max,preview)
  local ok,hp,width,gap,u=pcall(plateLayout)
  if not ok then hp=nil end
  if comboTestUntil and not hp then
   hp,width,gap=samplePlate()
  elseif sample then sample:Hide() end
  if not hp then
   if not preview then return false end
   hp,width,gap=panel,math.min(db.width,240),6
  end
  local step=math.floor(width*.85/math.max(5,max)+.5)
  if anchor==hp and token==u and spacing==step then gap=math.max(gap,offset) end
  -- The cached cast clearance and the signed user adjustment are independent.
  if anchor~=hp or offset~=gap or combo.shift~=db.comboY then
   combo:ClearAllPoints()
   combo:SetPoint("TOP",hp,"BOTTOM",0,db.comboY-gap)
   combo.shift=db.comboY
  end
  anchor,token,offset=hp,u,gap
  if spacing~=step or combo.limit~=max then
   spacing,combo.limit=step,max
   combo:SetSize(step*max,step)
   for i=1,max do
    local t=combo.gems[i]
    if not t then
     t=combo:CreateTexture(nil,"ARTWORK")
     t:SetTexture("Interface\\AddOns\\AuraVision\\Combo.tga")
     combo.gems[i]=t
    end
    t:SetSize(step-1,step-1)
    t:ClearAllPoints()
    t:SetPoint("CENTER",combo,"CENTER",(i-(max+1)/2)*step,0)
    t:Show()
   end
   for i=max+1,#combo.gems do combo.gems[i]:Hide() end
  end
  return true
 end
 updateCombo=function(preview)
  watch=false
  if not db or db.hideCombo then hide() return end
  preview=comboTestUntil or preview
  local _,class=UnitClass("player")
  local cat=class=="DRUID" and GetShapeshiftFormID and GetShapeshiftFormID()==1
  if (not comboTestUntil and class~="ROGUE" and not cat) or
     (not preview and (not UnitExists("target") or UnitIsDeadOrGhost("target"))) then hide() return end
  local power=Enum and Enum.PowerType and Enum.PowerType.ComboPoints or 4
  local max=UnitPowerMax and UnitPowerMax("player",power)
  if secret(max) or not max or max<1 or max>10 then max=5 end
  local value
  if comboTestUntil then
   -- Start at three, cycle through every fill level and hold full for a beat.
   local tick=math.floor(GetTime()-(comboTestUntil-40))
   value=math.min(max,1+(tick+2)%(max+1))
  elseif preview then value=max
  else
   value=GetComboPoints and GetComboPoints("player","target")
   if secret(value) then hide() return end
   if value==nil and UnitPower then value=UnitPower("player",power) end
  end
  if secret(value) or not value or (value==0 and not combat) then hide() return end
  watch=true
  if layoutDirty or not anchor or combo.limit~=max or combo.preview~=preview or combo.shift~=db.comboY then
   local ok,placed=pcall(positionCombo,max,preview)
   layoutDirty=false
   if not ok or not placed then hide() return end
   combo.preview=preview
  end
  value=math.min(value,max)
  if combo.opacity~=db.opacity then combo:SetAlpha(db.opacity/100) combo.opacity=db.opacity end
  if combo.points~=value or combo.style~=db.comboStyle or combo.capacity~=max then
   combo.points,combo.style,combo.capacity=value,db.comboStyle,max
   for i=1,max do
    local phase=i>value and 0 or value==max and 2 or 1
    comboArt(combo.gems[i],db.comboStyle,phase)
   end
  end
  combo:Show()
 end
 comboPlateEvent=function(event,u)
  if not watch then return end
  if event=="NAME_PLATE_UNIT_REMOVED" then
   if token and token==u then hide() return end
   if token then return end
  elseif event=="NAME_PLATE_UNIT_ADDED" then
   if UnitIsUnit and not UnitIsUnit(u,"target") then return end
  else
   hide()
   return -- PLAYER_TARGET_CHANGED and PLAYER_ENTERING_WORLD also call refresh.
  end
  layoutDirty=true
  updateCombo(testing or editing)
 end
 -- A plate can be styled after NAME_PLATE_UNIT_ADDED or recycled in combat.
 -- Movement itself is handled by the anchor, no per-frame coordinate copies.
 checkComboPlate=function(dt)
  if not watch then return end
  elapsed=elapsed+dt
  if elapsed>=.2 then
   elapsed=0
   layoutDirty=true
   updateCombo(testing or editing)
  end
 end
end
local function refresh()
 if not db then return end
 local edit=inEditor()
 fallbackVisible=false
 watchThreshold=false
 for _,e in ipairs(db.procs) do if e.minStacks then watchThreshold=true break end end
 local demo=edit or testing
 updateCombo(demo)
 if panel.opacity~=db.opacity then panel:SetAlpha(db.opacity/100) panel.opacity=db.opacity end
 if editing~=edit then
  stop()
  editing=edit
  panel:SetFrameStrata(edit and "FULLSCREEN_DIALOG" or "MEDIUM")
 end
 panel:EnableMouse(edit)
 grip:SetShown(edit)
 shade:SetShown(edit)
 caption:SetShown(edit and #db.procs==0)
 syncSlots()
 local n,now=0,GetTime()
 local order=merged()
 local visible={}
 local function row(name,pic,duration,expires,count,entry)
  n=n+1
  local b=bars[n] or bar(panel)
  bars[n]=b
  b:EnableMouse(false)
  visible[entry or false]=b
  layoutBar(b)
  if b.countSize~=db.countSize or b.hideCounts~=db.hideCounts then
   styleCount(b.count)
   b.countSize,b.hideCounts=db.countSize,db.hideCounts
  end
  b.count:SetText(count or "")
  b:SetAlpha(1)
  if entry and entry.selfBuff then b:SetStatusBarColor(.16,.78,.34) elseif entry and entry.barPos then b:SetStatusBarColor(.12,.67,.68) else b:SetStatusBarColor(.98,.46,.17) end
  b.pic:SetDesaturated(false)
  b.pic:SetTexture(pic or icon)
  b.title:SetText(name)
  b.ends=expires and expires>now and expires or nil
  local left=b.ends and b.ends-now
  b:SetMinMaxValues(0,math.max(duration or 0,left or 1))
  b:SetValue(left or 1)
  updateTime(b,left)
  b:Show()
 end
 -- Allocate player rows first so losing the target never reuses their frames.
 -- The merged list below still determines screen order.
 if not demo and #order>#db.list then
  for _,e in ipairs(db.procs) do
   local a=active[e.id or e.name]
   if e.barPos and manualProc(e) and a and enough(e,a) and (not a.expirationTime or a.expirationTime==0 or a.expirationTime>now) then
    if managed[e] then fallbackVisible=true end
    local duration=a.duration
    if (not duration or duration<=0) and a.thresholdStart and a.expirationTime then
     duration=a.expirationTime-a.thresholdStart
    end
    row(e.name,a.icon or e.pic,duration,a.expirationTime,stacks(a),e)
   end
  end
 end
 if demo then
  if #order==0 then order[1]={name="Пример эффекта",pic=icon} end
  for i,e in ipairs(order) do row(e.name,e.pic,20,now+16-((i-1)%3)*5,e.stackable and 2 or "",e) end
 elseif combat and #db.list>0 and UnitExists("target") and not UnitIsDeadOrGhost("target") then
  local found={}
  restricted=false
  local function read(all)
   for i=1,80 do
    local a=mine("target",i,all)
    if a==nil then break end
    if a and (not a.expirationTime or a.expirationTime==0 or a.expirationTime>now) then
     for _,e in ipairs(db.list) do
      if accepts(e,a.spellId,a.name) then
       found[e]=a
      end
     end
    end
   end
  end
  read(false)
  if not next(found) then read(true) end
  local saved=current()
  for _,e in ipairs(db.list) do
   local a=found[e]
   local t=saved and saved[e]
   if not a and restricted and roots(e) then
    local get=C_UnitAuras.GetAuraDataBySpellName
    local direct=lookup(get,"target",e.name,"HARMFUL|PLAYER")
    if direct and not secret(direct.sourceUnit) and direct.sourceUnit=="player"
      and not secret(direct.spellId) and not secret(direct.expirationTime)
      and not secret(direct.duration) and not secret(direct.icon)
      and (not e.bind or direct.spellId==e.bind)
      and (not direct.expirationTime or direct.expirationTime==0 or direct.expirationTime>now) then a=direct end
   end
   learnStacks(e,a)
   if e.minStacks and not enough(e,a) then
    if saved then saved[e]=nil end
   elseif a then
    row(e.name,e.pic or a.icon,a.duration,a.expirationTime,stacks(a),e)
    if a.duration and a.duration>0 then e.learned=a.duration end
    if a.expirationTime and a.expirationTime>now then
     if not saved then saved=current(true) end
     if not t then t={} saved[e]=t end
     t.duration,t.expires,t.pending=a.duration,a.expirationTime,nil
     t.instance=not secret(a.auraInstanceID) and a.auraInstanceID or nil
    elseif saved then saved[e]=nil end
   elseif t and t.expires>now and restricted and not roots(e) then
    row("~ "..e.name,e.pic,t.duration,t.expires,nil,e)
   elseif t and (t.expires<=now or not t.pending or now>t.pending) then saved[e]=nil end
  end
 end
 for i=n+1,#bars do bars[i]:Hide() end
 -- Keep the bottom of the edit area fixed. Move ordinary anchors, never the
 -- client's aura buttons, while a fight is in progress.
 local total=math.max(1,#order)
 panel:SetWidth(db.width+62)
 panel:SetHeight(46+total*db.rowHeight+(total-1)*db.gap)
 local used,top=0,22
 local step=db.rowHeight+db.gap
 for i=#order,1,-1 do
  local e=order[i]
  local line=visible[e]
  local slot=e.barPos and managed[e] and slots["FDB:"..managed[e]]
  if slot and slot.enabled then
   -- Keep one native bar across readable and restricted updates.
   local aura=active[managed[e]]
   local known=aura and not aura.unknownCount and not secret(aura.applications) and aura.applications~=nil
   local below=e.minStacks and known and aura.applications>0 and aura.applications<e.minStacks
   local reserve=below or line or demo
   local alpha=reserve and 0 or 1
   if e.minStacks and not demo then
    traceRow(slot,managed[e],below and "below" or line and "lua" or "native",
     known and aura.applications or "?",22+used*step)
   end
   if slot.lineAlpha~=alpha then
    slot.line:SetAlpha(alpha)
    slot.lineAlpha=alpha
   end
   if below or demo then slot=nil end
  end
  local y=22+used*step
  -- Blizzard can still display a slot when Lua no longer sees the aura.
  -- Keep icons above its upper edge without moving the other rows.
  if line or (slot and slot.enabled) then top=y+db.rowHeight end
  if slot and slot.enabled and slot.anchorY~=y then
   slot.anchorY=y
   slot.origin:SetPoint("BOTTOMLEFT",panel,"BOTTOMLEFT",55,y)
  end
  if line then
   if line.anchorY~=y then
    line.anchorY=y
    line:SetPoint("BOTTOMLEFT",panel,"BOTTOMLEFT",55,y)
   end
   used=used+1
  elseif slot and slot.enabled and (combat or active[managed[e]]) then
   -- The client alone knows if this particular proc is visible in combat.
   used=used+1
  end
 end
 if iconOrigin.anchorY~=top then
  iconOrigin.anchorY=top
  iconOrigin:SetPoint("BOTTOMLEFT",panel,"BOTTOMLEFT",0,top+5)
 end
 local k=showProcs(demo,now)
 panel:SetShown(n>0 or k>0)
end
local function movePanel(arg)
 if arg=="reset" then stop() db.x=nil db.y=nil place() manual=false
 else manual=not manual end
 refresh()
end
w=CreateFrame("Frame","AuraVisionWindow",UIParent)
w:SetSize(518,590)
fill(w,"BACKGROUND",0,.63,.48,.26)
fill(w,"BORDER",2,.055,.047,.045)
local header=surface(w,5,-5,508,44,.16,.105,.061)
local crest=picture(header,36)
crest:ClearAllPoints()
crest:SetPoint("LEFT",header,"LEFT",5,0)
crest:SetTexture(icon)
local close=CreateFrame("Button",nil,w,"UIPanelCloseButton")
close:SetPoint("TOPRIGHT",w,"TOPRIGHT",-8,-10)
close:SetScript("OnClick",function() w:Hide() end)
w:SetClampedToScreen(true)
w:SetPoint("CENTER")
w:SetFrameStrata("DIALOG")
w:EnableMouse(true)
w:SetMovable(true)
w:RegisterForDrag("LeftButton")
w:SetScript("OnDragStart",w.StartMoving)
w:SetScript("OnDragStop",w.StopMovingOrSizing)
w:Hide()
table.insert(UISpecialFrames,"AuraVisionWindow")
local heading=label(header,51,-13,"AuraVision 1.0.0")
heading:SetFont(STANDARD_TEXT_FONT,15,"OUTLINE")
heading:SetTextColor(1,.83,.47)
local content=CreateFrame("Frame",nil,w)
content:SetSize(430,540)
content:SetPoint("TOP",w,"TOP",0,-4)
local page,selected=1,nil
local rows={}
local status=label(w,226,-521,"")
status:SetSize(66,18)
status:SetJustifyH("CENTER")
status:SetTextColor(.94,.8,.54)
local settings=CreateFrame("Frame",nil,content)
settings:SetAllPoints(w)
settings:Hide()
local updateSettings
local controls,settingsSliders={},{}
local tabs={}
local prev,nextPage,box,bindButton
local function configAllowed()
 if combat or (InCombatLockdown and InCombatLockdown()) then
  print("AuraVision: измените расположение после боя")
  return false
 end
 return true
end
local mode="dots"
local function entries()
 return mode=="dots" and merged() or mode=="procs" and db.procs or {}
end
local function stackControl(r,e)
 local show=e.stackable or e.minStacks~=nil
 r.threshold:SetShown(show)
 r.title:SetWidth(show and 196 or 278)
 r.sub:SetWidth(show and 196 or 278)
 if show then
  local n=e.minStacks or 1
  r.value:SetText(tostring(n))
  r.minus:SetEnabled(n>1)
  r.plus:SetEnabled(n<999)
 end
end
updateThreshold=function(e)
 for _,r in ipairs(rows) do if r.entry==e then stackControl(r,e) end end
end
local function updateProcRows()
  if mode=="dots" or mode=="settings" then return end
 for _,r in ipairs(rows) do
  local e=r.entry
  if e then
   local a=active[e.id or e.name]
   r.sub:SetText((mode=="procs" and (e.barPos and "Полоска • " or  "Иконка • ") or "")..(combat and managed[e] and "Отображает WoW" or a and "|cff70ff90Активен|r" or "Не обнаружен")..(e.id and " • ID "..e.id or " • по имени"))
   r.pic:SetTexture(a and a.icon or e.pic or 134400)
  end
 end
end
local function draw()
 local config=mode=="settings"
 P.show(mode=="profiles")
 for key,t in pairs(tabs) do
  local current=key==mode
  t:SetEnabled(not current)
  t:SetDisabledFontObject("GameFontHighlightSmall")
  if current then
   t.edge:SetColorTexture(1,.74,.28,1)
   t.face:SetColorTexture(.38,.23,.08,1)
  else
   t.edge:SetColorTexture(.4,.31,.18,1)
   t.face:SetColorTexture(.12,.095,.07,1)
  end
 end
 for _,c in ipairs(controls) do c:SetShown(not config and mode~="profiles") end
 settings:SetShown(config)
 if config then
  updateSettings()
  for key,o in pairs(settingsSliders) do
   o.text:SetText(o.caption.."  "..db[key])
   o.slider:SetValue(db[key])
  end
 end
 local list=entries()
 page=math.min(page,math.max(1,math.ceil(#list/7)))
 local hasSelection=false
 for i=(page-1)*7+1,page*7 do
  if mode=="dots" and selected and not selected.barPos and list[i]==selected then hasSelection=true end
 end
 if not hasSelection then
  selected=nil
  box:SetText("")
  box:ClearFocus()
 end
 bindButton:SetEnabled(hasSelection)
 for i,r in ipairs(rows) do
  r.index=(page-1)*7+i
  local e=list[r.index]
  r.entry=e
  r:SetShown(e~=nil)
  if e then
   r.chosen:SetShown(mode=="dots" and e==selected)
   r.pic:SetTexture(e.pic or 134400)
   r.title:SetText(e.name)
   stackControl(r,e)
   r.sub:SetText(e.selfBuff and "|cff58e984Бафф на мне|r" or e.barPos and "Прок на персонаже" or e.bind and ("Эффект "..e.bind) or (e.item and (e.sid and ("Эффект "..e.sid) or "Укажите ID эффекта") or "По названию и ID"))
   if mode=="procs" or e.barPos then r.pick:SetText(e.barPos and "Полоска" or "Иконка")
   else r.pick:SetText("ID дебаффа") end
  end
 end
 updateProcRows()
 local pages=math.max(1,math.ceil(#list/7))
 status:SetText(page.." / "..pages)
 prev:SetEnabled(page>1)
 nextPage:SetEnabled(page<pages)
 refresh()
end
local function add(e)
 mode="dots"
 box:SetText("")
 for _,v in ipairs(db.list) do
  if v.item==e.item and v.id==e.id then selected=v print("AuraVision: уже в списке") draw() return end
 end
 if helpful(e) then
  local buff=moveBuff(e,#merged()+1)
  selected=nil
  page=math.ceil(buff.barPos/7)
  scanPlayer()
  draw()
  return
 end
 table.insert(db.list,e)
 page=math.ceil(#merged()/7)
 selected=e
 draw()
end
-- Remember the source only while a matching action is on the cursor.
local finishCopy
do
 local api=C_ActionBar or {}
 local info=GetActionInfo or api.GetActionInfo
 local place=PlaceAction or api.PlaceAction
 local original={}
 local source,spellID
 local function capture(slot)
  if not info or not place or not slot or slot<1 then return end
  local kind,id=info(slot)
  local previous=original[slot]
  original[slot]=kind=="spell" and id or nil
  if kind or (InCombatLockdown and InCombatLockdown()) then return end
  local cursor,index,_,sid=GetCursorInfo()
  if cursor=="spell" and previous and previous==(sid or index) then
   source,spellID=slot,previous
  end
 end
 if info and place then
  local listener=CreateFrame("Frame")
  listener:RegisterEvent("PLAYER_ENTERING_WORLD")
  listener:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
  listener:RegisterEvent("CURSOR_CHANGED")
  listener:SetScript("OnEvent",function(_,event,slot)
   if event=="CURSOR_CHANGED" then
    local kind,id,_,sid=GetCursorInfo()
    if kind~="spell" or (sid or id)~=spellID then source,spellID=nil,nil end
   elseif event=="PLAYER_ENTERING_WORLD" or not slot or slot==0 then
    for i=1,180 do
     local kind,id=info(i)
     original[i]=kind=="spell" and id or nil
    end
   else capture(slot) end
  end)
  local function picked(slot)
   if not slot or slot<1 or info(slot) then return end
   local kind,id,_,sid=GetCursorInfo()
   if kind=="spell" then source,spellID=slot,sid or id end
  end
  if hooksecurefunc then
   if PickupAction then hooksecurefunc("PickupAction",picked) end
   if api.PickupAction then hooksecurefunc(api,"PickupAction",picked) end
  end
 end
 finishCopy=function(id)
  local slot=source
  local restore=slot and spellID==id
  source,spellID=nil,nil
  if not restore then ClearCursor() return end
  local kind,index,_,sid=GetCursorInfo()
  if kind~="spell" or (sid or index)~=id then return end
  if not info(slot) and not (InCombatLockdown and InCombatLockdown()) then
   local ok=pcall(place,slot)
   if ok and info(slot) then return end
  end
  print("AuraVision: умение скопировано. Верните значок с курсора на панель.")
 end
end
local function drop()
 local kind,id,link,sid=GetCursorInfo()
 if kind=="spell" then
  sid=sid or id
  local name,pic=spell(sid)
  if not name then return end
  finishCopy(sid)
  add({id=sid,sid=sid,name=name,pic=pic})
  return
 elseif kind=="item" then
  local api=C_Item or {}
  local name=(api.GetItemInfo or GetItemInfo)(link or id)
  if not name then print("AuraVision: повторите после загрузки предмета") return end
  local _,proc=(api.GetItemSpell or GetItemSpell)(id)
  add({item=true,id=id,sid=proc,name=name,pic=(api.GetItemIconByID or GetItemIcon)(id)})
 else print("AuraVision: перетащите умение из книги или предмет из сумки") return end
 ClearCursor()
end
local function addProc(e)
 mode="procs"
 for i,v in ipairs(db.procs) do
  if (v.id and v.id==e.id) or ((not v.id or not e.id) and v.name==e.name) then
   page=math.ceil(i/7) draw() return
  end
 end
 table.insert(db.procs,e)
 scanPlayer()
 page=math.ceil(#db.procs/7)
 draw()
end
local zone=button(w,16,-136,486,"+   Перетащите умение или предмет",drop)
zone:SetScript("OnReceiveDrag",drop)
w:SetScript("OnReceiveDrag",drop)
local drag
local function endSort(commit)
 if not drag then return end
 local d=drag
 drag=nil
 d.source:SetScript("OnUpdate",nil)
 d.source:SetAlpha(1)
 for _,r in ipairs(rows) do r.mark:Hide() end
 if not commit or not d.target or mode~=d.mode or not configAllowed() then return end
 local list=entries()
 if list[d.from]~=d.entry then return end
 table.insert(list,d.target,table.remove(list,d.from))
 if mode=="dots" then saveOrder(list) end
 draw()
end
local function sortOver(self,dt)
 if not drag then return end
 local x,y=GetCursorPosition()
 local scale=w:GetEffectiveScale()
 x,y=x/scale-w:GetLeft(),w:GetTop()-y/scale
 drag.target=nil
 for _,r in ipairs(rows) do r.mark:Hide() end
 if x<16 or x>502 then return end
 local dir=(y>=136 and y<174) and -1 or (y>=510 and y<=544) and 1 or 0
 if dir~=0 then
  drag.delay=drag.delay+dt
  if drag.delay>.55 then
   drag.delay=0
   page=math.max(1,page+dir)
   draw()
  end
  return
 end
 drag.delay=0
 local target=rows[math.floor((y-174)/48)+1]
 if target and target.entry then
  drag.target=target.index
  target.mark:Show()
 end
end
w:SetScript("OnHide",function() endSort(false) P.show(false) end)
local function switchView(e)
 if not configAllowed() then return end
 local list=merged()
 if e.barPos then
  saveOrder(list,e)
  e.barPos=nil
 else
  e.barPos=#list+1
 end
 draw()
end
for i=1,7 do
 local r=CreateFrame("Frame",nil,w)
 rows[i]=r
 r:SetSize(486,45)
 r:SetPoint("TOPLEFT",16,-174-(i-1)*48)
 fill(r,"BACKGROUND",0,.26,.21,.15)
 fill(r,"BORDER",1,.105,.097,.09)
 r.chosen=fill(r,"BORDER",1,.58,.34,.06,.5)
 r.chosen:Hide()
 fill(r,"HIGHLIGHT",1,.91,.65,.25,.13)
 r.mark=r:CreateTexture(nil,"BORDER")
 r.mark:SetAllPoints()
 r.mark:SetColorTexture(.14,.62,.92,.44)
 r.mark:Hide()
 r:EnableMouse(true)
 r:RegisterForDrag("LeftButton")
 r:SetScript("OnDragStart",function()
  if not configAllowed() then return end
  drag={source=r,mode=mode,from=r.index,entry=r.entry,delay=0}
  r:SetAlpha(.55)
  r:SetScript("OnUpdate",sortOver)
 end)
 r:SetScript("OnDragStop",function() endSort(true) end)
 local rim=surface(r,6,-4,37,37,.055,.04,.026)
 r.pic=picture(rim,33)
 r.pic:ClearAllPoints()
 r.pic:SetPoint("CENTER",rim,"CENTER")
 r.title=label(r,54,-6,"")
 r.title:SetSize(208,16)
 r.title:SetJustifyH("LEFT")
 r.title:SetWordWrap(false)
 r.sub=label(r,54,-25,"")
 r.sub:SetFontObject("GameFontNormalSmall")
 r.sub:SetTextColor(.82,.68,.45)
 r.sub:SetSize(208,15)
 r.sub:SetJustifyH("LEFT")
 r.sub:SetWordWrap(false)
 r.threshold=surface(r,254,-9,82,26,.065,.05,.035)
 r.value=label(r.threshold,24,-4,"1")
 r.value:SetSize(34,18)
 r.value:SetJustifyH("CENTER")
 r.value:SetTextColor(1,.83,.47)
 local function adjust(delta)
  local e=r.entry
  if not e or not (e.stackable or e.minStacks) or not configAllowed() then return end
  local n=math.min(999,(e.minStacks or 1)+delta)
  e.minStacks=n>1 and n or nil
  scanPlayer()
  draw()
 end
 r.minus=button(r.threshold,1,-1,23,"-",function() adjust(-1) end)
 r.plus=button(r.threshold,58,-1,23,"+",function() adjust(1) end)
 for _,control in ipairs({r.minus,r.plus}) do
  control:SetScript("OnEnter",function(self)
   GameTooltip:SetOwner(self,"ANCHOR_TOP")
   GameTooltip:SetText("Показывать от указанного числа стаков")
   GameTooltip:AddLine("1 — показывать сразу при появлении эффекта.",1,.83,.47)
   GameTooltip:Show()
  end)
  control:SetScript("OnLeave",function() GameTooltip:Hide() end)
 end
 r.pick=button(r,342,-10,98,"ID дебаффа",function()
  if mode=="procs" or r.entry.barPos then switchView(r.entry)
  else selected=r.entry box:SetText(selected.bind and tostring(selected.bind) or "") box:SetFocus() box:HighlightText() draw() end
 end)
 r.pick:SetScript("OnEnter",function(self)
  GameTooltip:SetOwner(self,"ANCHOR_TOP")
  if mode=="procs" or r.entry.barPos then
   GameTooltip:SetText(r.entry.barPos and "Показывать иконкой" or "Показывать полоской")
  else
   GameTooltip:SetText("Изменить ID дебаффа в поле сверху")
  end
  GameTooltip:Show()
 end)
 r.pick:SetScript("OnLeave",function() GameTooltip:Hide() end)
 r.remove=button(r,449,-10,27,"X",function()
  if selected==r.entry then selected=nil end
  if r.entry.barPos or mode=="procs" then
   if not configAllowed() then return end
   saveOrder(merged(),r.entry)
   for j,v in ipairs(db.procs) do if v==r.entry then table.remove(db.procs,j) break end end
  else
   local list=merged()
   table.remove(list,r.index)
   saveOrder(list)
  end
  draw()
 end)
 r.remove.face:SetColorTexture(.29,.07,.045,1)
end
local left=surface(w,16,-59,239,69,.105,.087,.067)
local right=surface(w,263,-59,239,69,.105,.087,.067)
label(left,11,-10,"ID дебаффа"):SetTextColor(1,.82,.46)
box=CreateFrame("EditBox",nil,left,"InputBoxTemplate")
box:SetSize(108,22)
box:SetPoint("TOPLEFT",16,-36)
box:SetAutoFocus(false)
box:SetNumeric(true)
box:SetScript("OnEscapePressed",box.ClearFocus)
box:SetScript("OnEnter",function(self)
 GameTooltip:SetOwner(self,"ANCHOR_TOP")
 GameTooltip:SetText(selected and selected.name or "Нажмите «ID дебаффа» у нужной полоски")
 GameTooltip:AddLine("Введите 0 для сброса привязки.",1,.83,.47)
 GameTooltip:Show()
end)
box:SetScript("OnLeave",function() GameTooltip:Hide() end)
bindButton=button(left,133,-35,96,"Привязать",function()
 if mode~="dots" or not selected or box:GetText()=="" then return end
 local id=box:GetNumber()
 local newID=id>0 and id or nil
 if selected.bind~=newID then selected.stackable=nil selected.stackConfirmed=nil selected.minStacks=nil end
 selected.bind=newID
 migrateBuffs()
 if selected.barPos then selected=nil scanPlayer() end
 box:SetText("")
 box:ClearFocus()
 draw()
end)
box:SetScript("OnEnterPressed",function() bindButton:Click() end)
local targetButton=button(left,133,-6,96,"ID на цели",function()
 print("AuraVision: ваши дебаффы на цели")
 if not UnitExists("target") then return end
 for i=1,80 do
  local a=mine("target",i)
  if a==nil then break end
  if a then print(a.name,a.spellId) end
 end
end)
targetButton:SetHeight(21)
prev=button(w,193,-519,28,"<",function() page=math.max(1,page-1) draw() end)
nextPage=button(w,297,-519,28,">",function() page=page+1 draw() end)
prev:SetHeight(20)
nextPage:SetHeight(20)
local function option(key,caption,y,lo,hi)
 local t=label(settings,20,y,"")
 local f=CreateFrame("Slider",nil,settings)
 settingsSliders[key]={slider=f,text=t,caption=caption}
 f:SetOrientation("HORIZONTAL")
 f:SetSize(460,20)
 f:SetPoint("TOPLEFT",24,y-18)
 local track=f:CreateTexture(nil,"BACKGROUND")
 track:SetSize(460,5)
 track:SetPoint("CENTER")
 track:SetColorTexture(.38,.45,.5,1)
 f:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
 f:SetMinMaxValues(lo,hi)
 f:SetValueStep(1)
 f:SetObeyStepOnDrag(true)
 f:SetScript("OnValueChanged",function(_,v)
  if not db then return end
  v=math.floor(v+.5)
  t:SetText(caption.."  "..v)
  if db[key]==v then return end
  db[key]=v
  refresh()
 end)
 return f
end
option("opacity","Непрозрачность, %",-268,10,100)
option("textSize","Размер текста",-226,9,22)
option("rowHeight","Высота полосок",-100,16,48)
option("gap","Расстояние между полосками",-142,0,100)
option("countSize","Размер цифр стаков",-310,10,26)
option("iconSize","Размер значков проков",-184,20,90)
local slider=option("width","Ширина полосок",-58,140,520)
do
 local fonts={"Обычный","Имена","Урон"}
 local function switch(fn)
  return function() fn() updateSettings() refresh() end
 end
 local count=button(settings,20,-354,230,"",switch(function() db.hideCounts=not db.hideCounts end))
 local names=button(settings,258,-354,230,"",switch(function() db.hideNames=not db.hideNames end))
 local font=button(settings,20,-385,230,"",switch(function() db.font=db.font%3+1 end))
 local test=button(settings,258,-385,230,"",switch(function()
  if configAllowed() then
   comboTestUntil=nil
   if testing then testing=false scanPlayer() else testing=GetTime()+40 end
  end
 end))
 local styles=P.comboStyles
 local choices={}
 local group=surface(settings,16,-449,486,94,.10,.08,.065)
 local heading=label(group,12,-10,"Комбо-очки")
 heading:SetTextColor(1,.8,.36)
 local selectedStyle=label(group,12,-29,"")
 local showCombo=button(group,9,-58,155,"",switch(function()
  db.hideCombo=not db.hideCombo
  comboTestUntil=nil
 end))
 local tryCombo=button(group,170,-58,109,"",switch(function()
  if db.hideCombo or not configAllowed() then return end
  if testing then testing=false scanPlayer() end
  comboTestUntil=not comboTestUntil and GetTime()+40 or nil
 end))
 local function hint(b,text,detail)
  b:SetScript("OnEnter",function(self)
   GameTooltip:SetOwner(self,"ANCHOR_TOP")
   GameTooltip:SetText(text)
   GameTooltip:AddLine(detail,1,.83,.47,true)
   GameTooltip:Show()
  end)
  b:SetScript("OnLeave",function() GameTooltip:Hide() end)
 end
 hint(tryCombo,"Тест комбо-очков","Выберите цель или настройте положение на примере рядом с окном. При входе в бой тест завершится.")
 local function arrow(x,direction)
  local b=button(group,x,-58,30,"",switch(function()
   local step=IsShiftKeyDown and IsShiftKeyDown() and 5 or 1
   db.comboY=math.max(-P.comboRange,math.min(P.comboRange,db.comboY+direction*step))
  end))
  local t=b:CreateTexture(nil,"ARTWORK")
  t:SetTexture(direction>0 and "Interface\\ChatFrame\\UI-ChatIcon-ScrollUp-Up" or "Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
  t:SetSize(21,21)
  t:SetPoint("CENTER")
  hint(b,direction>0 and "Поднять комбо-очки" or "Опустить комбо-очки","Нажатие сдвигает ряд на 1, с зажатым Shift — на 5.")
  return b
 end
 local down,up=arrow(288,-1),arrow(368,1)
 local shift=label(group,319,-60,"")
 shift:SetSize(48,20)
 shift:SetJustifyH("CENTER")
 local reset=button(group,404,-58,73,"Сброс",switch(function() db.comboY=0 end))
 hint(reset,"Сбросить смещение","Вернуть комбо-очки на исходную высоту под полоской каста.")
 settings:SetScript("OnHide",function()
  if comboTestUntil then comboTestUntil=nil updateCombo(testing or editing) end
 end)
 for i=1,#styles do
  local choice=button(group,247+(i-1)*39,-9,35,"",switch(function() db.comboStyle=i end))
  choice:SetHeight(38)
  local t=choice:CreateTexture(nil,"ARTWORK")
  t:SetTexture("Interface\\AddOns\\AuraVision\\Combo.tga")
  t:SetPoint("CENTER")
  t:SetSize(34,34)
  comboArt(t,i,1)
  choices[i]=choice
 end
 updateSettings=function()
  showCombo:SetText(db.hideCombo and "Показать комбо-очки" or "Скрыть комбо-очки")
  heading:SetText(db.hideCombo and "Комбо-очки  |cffaaaaaaВыкл.|r" or "Комбо-очки  |cff79df85Вкл.|r")
  tryCombo:SetText(comboTestUntil and "Стоп" or "Тест (40 сек.)")
  tryCombo:SetEnabled(not db.hideCombo and not combat)
  down:SetEnabled(not db.hideCombo and db.comboY> -P.comboRange)
  up:SetEnabled(not db.hideCombo and db.comboY<P.comboRange)
  shift:SetText((db.comboY>0 and "+" or "")..db.comboY)
  reset:SetEnabled(not db.hideCombo and db.comboY~=0)
  selectedStyle:SetText(styles[db.comboStyle])
  for i,choice in ipairs(choices) do
   choice:SetEnabled(not db.hideCombo)
   choice:SetAlpha(db.hideCombo and .45 or 1)
   if i==db.comboStyle then
    choice.edge:SetColorTexture(1,.8,.36,1)
    choice.face:SetColorTexture(.38,.23,.08,1)
   else
    choice.edge:SetColorTexture(.42,.32,.2,1)
    choice.face:SetColorTexture(.1,.085,.07,1)
   end
  end
  count:SetText(db.hideCounts and "Показать цифры стаков" or "Скрыть цифры стаков")
  names:SetText(db.hideNames and "Показать названия" or "Скрыть названия")
  font:SetText("Шрифт • "..fonts[db.font])
  test:SetText(testing and "Завершить тест" or "Тестовый режим (40 сек.)")
 end
end
button(settings,20,-416,110,"Ниже",function() db.y=(db.y or 110)-3 place() end)
button(settings,140,-416,110,"Выше",function() db.y=(db.y or 110)+3 place() end)
button(settings,258,-416,230,"Переместить панель",function()
 if configAllowed() then testing=false w:Hide() movePanel("") end
end)
local function endResize()
 resizing=nil
 grip:SetScript("OnUpdate",nil)
end
grip:SetScript("OnDragStop",endResize)
grip:SetScript("OnHide",endResize)
grip:SetScript("OnDragStart",function()
 if not editing then return end
 local x,y=GetCursorPosition()
 local scale=panel:GetEffectiveScale()
 local rows=math.max(1,#merged())
 local startHeight=rows*db.rowHeight
 local width,offset=db.width,db.x or 0
 resizing=true
 grip:SetScript("OnUpdate",function()
  if not resizing or not editing then endResize() return end
  local cx,cy=GetCursorPosition()
  local wanted=startHeight+(y-cy)/scale
  local h=math.max(16,math.min(48,math.floor(wanted/rows+.5)))
  local v=math.max(140,math.min(520,math.floor(width+(cx-x)/scale+.5)))
  if db.width==v and db.rowHeight==h then return end
  db.x=offset+(v-width)/2
  db.rowHeight=h
  db.width=v
  slider:SetValue(v)
  settingsSliders.rowHeight.slider:SetValue(h)
  place()
  refresh()
 end)
end)
local function tab(key,x,width,title)
 tabs[key]=button(w,x,-552,width,title,function()
  endSort(false)
  mode=key
  page=1
  draw()
 end)
end
tab("dots",16,117,"Полоски")
tab("procs",139,117,"Мои проки")
tab("settings",262,117,"Настройки")
tab("profiles",385,117,"Профили")
local input=CreateFrame("EditBox",nil,right,"InputBoxTemplate")
input:SetSize(108,22)
input:SetPoint("TOPLEFT",16,-36)
input:SetAutoFocus(false)
input:SetScript("OnEscapePressed",input.ClearFocus)
local preview=CreateFrame("Frame",nil,right)
preview:SetSize(217,22)
preview:SetPoint("TOPLEFT",11,-6)
local thumb=picture(preview,21)
local title=label(preview,0,-3,"")
title:SetSize(192,17)
title:SetJustifyH("LEFT")
title:SetWordWrap(false)
local function inspect()
 local s=(input:GetText() or ""):match("^%s*(.-)%s*$")
 local id=s:match("^%d+$") and tonumber(s)
 title:ClearAllPoints()
 if s=="" or (id and (id<1 or id>2147483647)) then
  thumb:Hide()
  title:SetPoint("TOPLEFT",0,-3)
  title:SetTextColor(1,.82,.46)
  title:SetText(s=="" and "Прок • ID или имя" or "Неверный ID")
  return
 end
 local a=active[id or s]
 local name,pic=spell(id)
 if a then name,pic=a.name,a.icon end
 thumb:SetTexture(pic or icon)
 thumb:Show()
 title:SetPoint("TOPLEFT",27,-3)
 title:SetTextColor(1,.82,.46)
 title:SetText((a and "|cff70ff90" or "")..(name or (id and "Неизвестный ID" or s))..(a and "|r" or ""))
 return {id=id,name=name or s,pic=pic}
end
input:SetScript("OnTextChanged",inspect)
local function submit()
 scanPlayer()
 local entry=inspect()
 if not entry then return end
 addProc(entry)
 input:SetText("")
 input:ClearFocus()
end
input:SetScript("OnEnterPressed",submit)
local addButton=button(right,133,-35,96,"Добавить",submit)
controls={left,right,zone,status,prev,nextPage}

-- A closed window with no tracked procs skips player updates; resync its preview.
w:SetScript("OnShow",function() if db then scanPlayer() end end)
local function toggle()
 if w:IsShown() then w:Hide() else w:Show() inspect() draw() end
end
local m=CreateFrame("Button","AuraVisionMinimapButton",Minimap)
m:SetSize(31,31)
m:SetFrameStrata("HIGH")
local face=picture(m,20)
face:ClearAllPoints()
face:SetPoint("TOPLEFT",m,"TOPLEFT",5,-5)
face:SetTexture(icon)
if m.CreateMaskTexture then
 local mask=m:CreateMaskTexture()
 if mask then
  mask:SetAllPoints(face)
  mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
  face:AddMaskTexture(mask)
 end
end
local ring=m:CreateTexture(nil,"OVERLAY")
ring:SetTexture(136430)
ring:SetSize(53,53)
ring:SetPoint("TOPLEFT",0,0)
m:SetHighlightTexture(136477)
m:RegisterForDrag("LeftButton")
m:SetScript("OnClick",toggle)
m:SetScript("OnReceiveDrag",function() w:Show() inspect() drop() end)
m:SetScript("OnEnter",function(self) GameTooltip:SetOwner(self,"ANCHOR_LEFT") GameTooltip:SetText("AuraVision • /av") GameTooltip:Show() end)
m:SetScript("OnLeave",function() GameTooltip:Hide() end)
local function position()
 if m:GetParent()~=Minimap then return end
 m:ClearAllPoints()
 m:SetPoint("CENTER",Minimap,"CENTER",math.cos(db.angle)*Minimap:GetWidth()/2,math.sin(db.angle)*Minimap:GetHeight()/2)
end
m:SetScript("OnDragStart",function()
 if m:GetParent()~=Minimap then return end
 m:SetScript("OnUpdate",function()
  local x,y=GetCursorPosition()
  local a,b=Minimap:GetCenter()
  local s=Minimap:GetEffectiveScale()
  db.angle=math.atan2(y/s-b,x/s-a)
  position()
 end)
end)
m:SetScript("OnDragStop",function() m:SetScript("OnUpdate",nil) end)
local recheck,stackElapsed=0,0
local pendingProfile=false
local function activate(profile)
 endSort(false)
 endResize()
 stop()
 manual=false
 page,selected=1,nil
 history,anonymous,active={},{},{}
 db=profile
 db.list=db.list or {}
 db.procs=db.procs or {}
 migrateBuffs()
 -- Discard old, manually enabled controls without discarding configured thresholds.
 for _,entries in ipairs({db.list,db.procs}) do
  for _,e in ipairs(entries) do
   if not e.stackConfirmed and not e.minStacks and not e.stackPreferenceLoaded then e.stackable=nil end
  end
 end
 local prefs=P.localStacks and P.localStacks[P.displayName]
 if prefs then
  for _,e in ipairs(db.procs) do
   if e.id and prefs[e.id] then
    e.stackable=true
    e.stackPreferenceLoaded=true
   end
  end
 end
 db.angle=db.angle or -2.3
 db.gap=db.gap or 8
 db.width=db.width or 206
 db.rowHeight=db.rowHeight or 18
 db.countSize=db.countSize or 17
 db.iconSize=db.iconSize or db.rowHeight+16
 db.opacity=db.opacity or 100
 db.textSize=db.textSize or 12
 db.font=db.font or 1
 -- In 0.34 both classes defaulted to cat eyes. Migrate that default once,
 -- then respect any explicit choice, including eyes on a rogue.
 local _,class=UnitClass("player")
 if not P.comboStyles[db.comboStyle] or (db.hideCombo==nil and db.comboStyle==4 and class=="ROGUE") then
  db.comboStyle=class=="ROGUE" and 6 or 4
 end
 if db.hideCombo==nil then db.hideCombo=false end
 db.comboY=math.max(-P.comboRange,math.min(P.comboRange,math.floor(tonumber(db.comboY) or 0)))
 comboTestUntil=nil
 testing=false
 updateSettings()
 slider:SetValue(db.width)
 scanPlayer()
 position()
 place()
 if w:IsShown() then draw() else refresh() end
end
local function applyProfile()
 if combat or (InCombatLockdown and InCombatLockdown()) then pendingProfile=true return end
 pendingProfile=false
 local profile=P.current()
 if db~=profile then activate(profile)
 elseif mode=="profiles" and w:IsShown() then P.show(true) end
end
P.build(content,label,button,applyProfile)
local talentEvents={"ACTIVE_TALENT_GROUP_CHANGED","ACTIVE_COMBAT_CONFIG_CHANGED","PLAYER_TALENT_UPDATE","PLAYER_SPECIALIZATION_CHANGED"}
local events=CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent",function(self,event,u,cast,id)
 if event=="PLAYER_LOGIN" then
  combat=UnitAffectingCombat("player") and true or false
  activate(P.login(AuraVisionDB))
  P.account.barTrace=P.account.barTrace or {}
  -- Keep the old character file as a fallback for the first migration.
  for _,ev in ipairs({"PLAYER_ENTERING_WORLD","PLAYER_TARGET_CHANGED","UNIT_AURA","PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED","UNIT_HEALTH","UNIT_SPELLCAST_SUCCEEDED","SPELLS_CHANGED"}) do self:RegisterEvent(ev) end
  for _,ev in ipairs({"NAME_PLATE_UNIT_ADDED","NAME_PLATE_UNIT_REMOVED","UNIT_POWER_UPDATE","UNIT_POWER_FREQUENT","UNIT_MAXPOWER","UNIT_COMBO_POINTS","UPDATE_SHAPESHIFT_FORM","PLAYER_COMBO_POINTS"}) do pcall(self.RegisterEvent,self,ev) end
  for _,ev in ipairs(talentEvents) do pcall(self.RegisterEvent,self,ev) end
 elseif event=="NAME_PLATE_UNIT_ADDED" or event=="NAME_PLATE_UNIT_REMOVED" then
  comboPlateEvent(event,u)
 elseif event=="UPDATE_SHAPESHIFT_FORM" or event=="PLAYER_COMBO_POINTS" or event=="UNIT_COMBO_POINTS" or
  ((event=="UNIT_POWER_UPDATE" or event=="UNIT_POWER_FREQUENT" or event=="UNIT_MAXPOWER") and u=="player" and (not cast or cast=="COMBO_POINTS")) then
  updateCombo(testing or editing)
 elseif event=="SPELLS_CHANGED" then rootName=nil names=setmetatable({},{__mode="k"})
 elseif event=="UNIT_SPELLCAST_SUCCEEDED" then
  if u=="player" then rememberCast(id) refresh() end
 elseif event=="PLAYER_REGEN_DISABLED" then
  combat=true manual=false testing=false comboTestUntil=nil
  updateSettings() scanPlayer() refresh()
 elseif event=="PLAYER_REGEN_ENABLED" then
  combat=false history={} anonymous={}
  applyProfile() updateSettings() scanPlayer() refresh()
 elseif event=="PLAYER_TARGET_CHANGED" then
  comboPlateEvent(event)
  anonymous={}
  -- refresh retires only stale target rows. Player procs stay visible.
  recheck=.16
  refresh()
 elseif event=="PLAYER_ENTERING_WORLD" then
  comboPlateEvent(event)
  comboTestUntil=nil
  combat=UnitAffectingCombat("player") and true or false
  if combat then testing=false manual=false end
  applyProfile() updateSettings() scanPlayer() refresh()
 elseif event=="ACTIVE_TALENT_GROUP_CHANGED" or event=="ACTIVE_COMBAT_CONFIG_CHANGED" or event=="PLAYER_TALENT_UPDATE" or event=="PLAYER_SPECIALIZATION_CHANGED" then
  pendingProfile=true
 elseif event=="UNIT_AURA" and u=="player" then
  -- The native aura container already updates these icons and bars itself.
  if not w:IsShown() then
   if #db.procs==0 then return end
   if combat and not needsPlayerScan() then
    for _,e in ipairs(db.procs) do
     if not e.stackable then learnStacks(e,playerBuff(e)) end
    end
    return
   end
  end
  scanPlayer()
  if watchThreshold then stackElapsed=.05 end
  if w:IsShown() then inspect() updateProcRows() end
  if #db.procs>0 then refresh() end
 elseif u=="target" and (event=="UNIT_AURA" or UnitIsDeadOrGhost("target")) then
  local saved=current()
  if saved and event=="UNIT_AURA" and not secret(cast) and type(cast)=="table" then
   local removed=cast.removedAuraInstanceIDs
   if not secret(removed) and type(removed)=="table" then
    for _,instance in ipairs(removed) do
     if not secret(instance) then
      for e,timer in pairs(saved) do if timer.instance==instance then saved[e]=nil end end
     end
    end
   end
  end
  refresh()
 end
end)
local elapsed,specElapsed=0,0
events:SetScript("OnUpdate",function(_,dt)
 if not db then return end
 if comboTestUntil and GetTime()>=comboTestUntil then
  comboTestUntil=nil
  updateSettings()
  updateCombo(testing or editing)
 end
 checkComboPlate(dt)
 if testing and GetTime()>=testing then
  testing=false
  updateSettings()
  scanPlayer()
  refresh()
 end
 if not combat then
  specElapsed=specElapsed+dt
  if specElapsed>=1 or (pendingProfile and specElapsed>=.15) then
   specElapsed=0
   if pendingProfile or P.group()~=P.account.characters[P.player].last then applyProfile() end
  end
 end
 if watchThreshold and not testing and not editing then
  stackElapsed=stackElapsed+dt
  if (retryAt and GetTime()>=retryAt) or (combat and stackElapsed>=.05) then
   stackElapsed=0
   local direct=C_UnitAuras.GetPlayerAuraBySpellID or C_UnitAuras.GetUnitAuraBySpellID
   local changed=retryAt~=nil
   if direct and not changed then
    for _,e in ipairs(db.procs) do
     if e.minStacks then
      local old=active[e.id or e.name]
      local id=managed[e]
      local slot=e.barPos and id and slots["FDB:"..id]
      if slot and old and enough(e,old) and (slot.lineAlpha==0)~=manualProc(e) then
       changed=true
       break
      end
      local a=playerBuff(e)
      if (not old and a) or (old and (not a or secret(old.applications) or
         old.applications~=a.applications or old.expirationTime~=a.expirationTime)) then
       changed=true
       break
      end
     end
    end
   end
   if changed then scanPlayer() refresh() end
  end
 end
 elapsed=elapsed+dt
 if combat and (#db.list>0 or #db.procs>0) then
  recheck=recheck+dt
  if recheck>=.2 then
   recheck=0
   cleanHistory(GetTime())
   local scan=needsPlayerScan()
   if watchThreshold then scanPlayer(false)
   elseif scan and (C_UnitAuras.GetPlayerAuraBySpellID or C_UnitAuras.GetUnitAuraBySpellID) then scanPlayer(true) end
   if #db.list>0 or scan then refresh() end
  end
 end
 if elapsed<.025 then return end
 elapsed=0
 if editing~=inEditor() then refresh() return end
 if testing or editing or not panel:IsShown() then return end
 local now=GetTime()
 for _,p in ipairs(badges) do
  if p:IsShown() and p.ends then
   if p.ends<=now then refresh() break end
   updateTime(p,math.ceil(p.ends-now))
  end
 end
 for _,b in ipairs(bars) do
  if b:IsShown() and b.ends then
   local left=b.ends-now
   if left<=0 then refresh() break end
   b:SetValue(left)
   updateTime(b,left)
  end
 end
end)
local function checkTarget()
 if not UnitExists("target") then print("AuraVision: выберите врага") return end
 refresh()
 print("AuraVision 1.0.0: панель",panel:IsShown() and "видна" or "скрыта")
 print("Бой:",tostring(combat),"Ограничение аур:",tostring(restricted))
 for i=1,80 do
  local a=mine("target",i)
  if a==nil then break end
  if a then print(a.name,a.spellId,matches(a) and "в списке" or "вне списка") end
 end
end
local function checkProcs()
 scanPlayer()
 refresh()
 print("AuraVision 1.0.0 • Проверка усилений")
 if nativeError then print("AuraContainer:",nativeError) end
 for _,e in ipairs(db.procs) do
  local a=active[e.id or e.name]
  local count=stacks(a)
  if e.minStacks then
   local state=count~="" and ("стаков "..count) or (managed[e] and "число недоступно, резерв WoW" or "нет данных о стаках")
   print(e.name,"порог",e.minStacks,state)
  else
  print(e.name,e.id or "по имени",managed[e] and "отображением управляет WoW" or (a and (count~="" and ("активен • заряды "..count) or "активен") or "отсутствует или скрыт клиентом"))
  end
 end
end

SLASH_AURAVISION1="/av"
SlashCmdList.AURAVISION=function(msg)
 local cmd=(msg or ""):lower():match("^%s*(.-)%s*$"):gsub("%s+"," ")
 if cmd=="" then toggle()
 elseif cmd=="move" then movePanel("")
 elseif cmd=="move reset" then movePanel("reset")
 elseif cmd=="check" then checkTarget()
 elseif cmd=="procs" then checkProcs()
 elseif cmd=="trace" then
  local t=P.account.barTrace or {}
  print("AuraVision 1.0.0 • последние изменения полосок")
  for i=math.max(1,#t-11),#t do print(t[i]) end
 else print("/av   /av move   /av move reset   /av check   /av procs") end
end
