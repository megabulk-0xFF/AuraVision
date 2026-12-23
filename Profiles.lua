local _,P=...
local account,player,group
local function number(fn)
 if not fn then return end
 local ok,n=pcall(fn)
 if ok and type(n)=="number" and n>=1 and n<=10 then return n end
end
function P.group()
 local api=C_SpecializationInfo or {}
 return number(api.GetActiveSpecGroup) or number(GetActiveTalentGroup) or group or 1
end
function P.unique(base)
 local name,i=base,1
 while account.profiles[name] do
  i=i+1
  name=base.." ("..i..")"
 end
 return name
end
local function empty() return {list={},procs={}} end
local function copy(t)
 if type(t)~="table" then return t end
 local r={}
 for k,v in pairs(t) do r[k]=copy(v) end
 return r
end
local function bucket(n)
 local c=account.characters[player]
 c.specs[n]=c.specs[n] or {names={}}
 return c.specs[n]
end
local function add(set,name,data)
 local key=P.unique(name)
 account.profiles[key]=data
 set.names[key]=name
 return key
end
local function populated(data)
 return data and (next(data.list or {}) or next(data.procs or {}))
end
local function promote(set)
 if set.draft and populated(account.profiles[set.draft]) then
  local key=set.draft
  set.names[key]=key
  set.selected=key
  set.draft=nil
 end
end
function P.resolve(who,n)
 local c=account.characters[who]
 local set=c and c.specs and c.specs[n]
 return set and set.selected
end
function P.login(old)
 AuraVisionAccount=AuraVisionAccount or {profiles={},characters={},classes={}}
 account=AuraVisionAccount
 local className,class=UnitClass("player")
 player=UnitName("player").." — "..GetRealmName()
 account.classes[class]=account.classes[class] or {name=className,links={}}
 local c=account.characters[player]
 if not c then
  c={class=class,links={},specs={}}
  account.characters[player]=c
  if old and next(old) then
   local set=bucket(P.group())
   set.selected=add(set,player,old)
  end
 elseif not c.specs then
  -- Migrate existing bindings once. Shared presets become independent copies.
  c.specs={}
  local home=c.last or P.group()
  local seen={}
  local function migrate(n,key)
   if not key or not account.profiles[key] then return end
   local set=bucket(n)
   local id=add(set,key,copy(account.profiles[key]))
   seen[key]=true
   return id
  end
  for n=1,math.max(c.groups or 2,home) do
   local key=c.links[n] or account.classes[class].links[n]
   if n==home then key=c.links[n] or c.links[0] or key or account.classes[class].links[0] or c.personal end
   if key then bucket(n).selected=migrate(n,key) end
  end
  if c.personal and not seen[c.personal] then migrate(home,c.personal) end
  for key in pairs(c.owned or {}) do if not seen[key] then migrate(home,key) end end
 end
 P.account,P.player=account,player
 return P.current()
end
function P.current()
 group=P.group()
 local char=account.characters[player]
 char.last=group
 char.groups=math.max(2,group,char.groups or 0,number(GetNumSpecGroups) or 0)
 local set=bucket(group)
 promote(set)
 if not set.selected and not set.draft then
  set.draft=P.unique("Основной")
  account.profiles[set.draft]=empty()
 end
 P.active=set.selected or set.draft
 P.displayName=set.names[P.active] or P.active
 return account.profiles[P.active]
end

-- A portable profile contains only display options and effect data. No player
-- names, account links or executable Lua are accepted in the transfer string.
local options={"width","rowHeight","gap","iconSize","countSize","hideCounts","x","y","angle"}
local legacy=#options
for _,k in ipairs({"opacity","font","textSize","hideNames"}) do options[#options+1]=k end
local beforeComboStyles=#options
options[#options+1]="comboStyle"
local beforeComboToggle=#options
options[#options+1]="hideCombo"
local beforeComboOffset=#options
options[#options+1]="comboY"
P.comboRange=100
P.comboStyles={"Рубины","Когти","Луны","Кошачьи глаза","Стрелы","Зелёные клинки"}
local fields={"id","name","sid","pic","item","bind","seconds","learned","stackable","barPos","learnedID","minStacks","selfBuff","sourceItem"}
local limits={comboY={-P.comboRange,P.comboRange},comboStyle={1,#P.comboStyles},minStacks={2,999},opacity={10,100},font={1,3},textSize={9,22},width={140,520},rowHeight={16,48},gap={0,100},iconSize={20,90},countSize={10,26},
 x={-30000,30000},y={-30000,30000},angle={-10,10},seconds={0,864000},learned={0,864000},barPos={1,500}}
local flags={selfBuff=true,hideNames=true,hideCounts=true,hideCombo=true,item=true,stackable=true}
local function encode(data,keys)
 local parts={}
 for i,k in ipairs(keys) do
  local v=data[k]
  if v==nil then parts[i]=""
  elseif k=="name" then parts[i]=(v:gsub(".",function(c) return string.format("%02x",c:byte()) end))
  elseif flags[k] then parts[i]=v and "1" or "0"
  else parts[i]=tostring(v) end
 end
 return table.concat(parts,",")
end
local function decode(line,keys)
 local result,i={},0
 for part in (line..","):gmatch("([^,]*),") do
  i=i+1
  local k=assert(keys[i])
  if part~="" then
   if k=="name" then
    assert(#part<=510 and #part%2==0 and not part:find("[^%x]"))
    local name=part:gsub("..",function(h) return string.char(tonumber(h,16)) end)
    assert(not name:find("[%z\1-\31\127|]"))
    result.name=name
   elseif flags[k] then
    assert(part=="0" or part=="1")
    result[k]=part=="1"
   else
    local n=assert(tonumber(part))
    local bound=limits[k]
    if bound then assert(n>=bound[1] and n<=bound[2])
    else assert(n>=1 and n<=2147483647) end
    if k~="x" and k~="y" and k~="angle" and k~="learned" and k~="seconds" then assert(n==math.floor(n)) end
    result[k]=n
   end
  end
 end
 assert(i==#keys or (keys==options and (i==legacy or i==beforeComboStyles or i==beforeComboToggle or i==beforeComboOffset)) or (keys==fields and i>=#fields-3))
 return result
end
local function checksum(s)
 local n=0
 for i=1,#s do n=(n*31+s:byte(i))%2147483647 end
 return tostring(n)
end
function P.export(profile)
 local parts={"BPDD1",encode(profile,options)}
 for _,e in ipairs(profile.list) do parts[#parts+1]="D"..encode(e,fields) end
 for _,e in ipairs(profile.procs or {}) do parts[#parts+1]="P"..encode(e,fields) end
 local body=table.concat(parts,";")
 return body.."#"..checksum(body)
end
function P.import(text)
 assert(#text<=100000)
 local body,sum=text:gsub("%s",""):match("^(BPDD1;[^#]+)#(%d+)$")
 assert(body and checksum(body)==sum)
 local p,seen,positions=nil,{},{}
 for line in body:sub(7):gmatch("[^;]+") do
  if not p then
   p=decode(line,options)
   p.list,p.procs={},{}
  else
   local kind=line:sub(1,1)
   local e=decode(line:sub(2),fields)
   assert(e.name and #p.list+#p.procs<500)
   if kind=="D" then
    assert(e.id and not e.barPos)
    table.insert(p.list,e)
   else
    assert(kind=="P" and not seen[e.id or e.name])
    seen[e.id or e.name]=true
    if e.barPos then assert(not positions[e.barPos]) positions[e.barPos]=true end
    table.insert(p.procs,e)
   end
  end
 end
 assert(p)
 for pos in pairs(positions) do assert(pos<=#p.list+#p.procs) end
 return p
end

function P.build(parent,label,button,apply)
 local frame=CreateFrame("Frame",nil,parent)
 frame:SetAllPoints(parent)
 frame:Hide()
 local class,spec,chosen,lastGroup
 local function line(y,width)
  local t=label(frame,18,-y,"")
  t:SetSize(width or 394,18)
  t:SetJustifyH("LEFT")
  t:SetWordWrap(false)
  return t
 end
 local function field(name,y,width,parent)
  local f=CreateFrame("EditBox",name,parent or frame,"InputBoxTemplate")
  f:SetSize(width,24)
  f:SetPoint("TOPLEFT",24,-y)
  f:SetAutoFocus(false)
  f:SetScript("OnEscapePressed",f.ClearFocus)
  return f
 end
 local function clean(s)
  return (s:gsub("%s*—%s*$",""))
 end
 local function tint(b,key,scale)
  local c=RAID_CLASS_COLORS and RAID_CLASS_COLORS[key]
  if not c then return end
  b.edge:SetColorTexture(c.r*.8,c.g*.8,c.b*.8,1)
  b.face:SetColorTexture(.04+c.r*scale,.04+c.g*scale,.04+c.b*scale,1)
 end
 local active=line(66)
 local message=line(511)
 local function notify(s) message:SetText(s) end
 local menu=CreateFrame("Frame",nil,frame)
 menu:SetFrameStrata("FULLSCREEN_DIALOG")
 menu:EnableMouse(true)
 local bg=menu:CreateTexture(nil,"BACKGROUND")
 bg:SetAllPoints()
 bg:SetColorTexture(.04,.04,.05,1)
 local choices,offset,onChoose
 local items={}
 local function specIcon(b,n)
  if not b.emblem then
   b.emblem=b:CreateTexture(nil,"ARTWORK")
   b.emblem:SetSize(20,20)
   b.emblem:SetPoint("LEFT",b,"LEFT",5,0)
   b.emblem:SetTexCoord(.07,.93,.07,.93)
  end
  local icon,best=nil,0
  if GetTalentTabInfo and GetNumTalentTabs then
   for i=1,number(GetNumTalentTabs) or 0 do
    local ok,id,name,desc,pic,spent=pcall(GetTalentTabInfo,i,false,false,n)
    if ok then
     if type(id)=="string" then pic,spent=name,desc end
     if type(spent)=="number" and spent>best and pic then best,icon=spent,pic end
    end
   end
  end
  local api=C_SpecializationInfo or {}
  local get=api.GetSpecialization or GetSpecialization
  local info=api.GetSpecializationInfo or GetSpecializationInfo
  if not icon and get and info then
   local ok,index=pcall(get,false,false,n)
   if ok and index then
    local valid,_,_,_,pic=pcall(info,index)
    if valid then icon=pic end
   end
  end
  b.emblem:SetTexture(icon or "Interface\\Icons\\ClassIcon_"..class)
 end
 local function paint()
  for i,b in ipairs(items) do
   local option=choices[offset+i]
   b:SetShown(option~=nil)
   if option then
    b:SetText(option[2])
    specIcon(b,option[1])
    if option[3] then tint(b,option[3],.24)
    else b.edge:SetColorTexture(.47,.35,.18,1) b.face:SetColorTexture(.16,.12,.08,1) end
   end
  end
 end
 local function scroll(delta)
  offset=math.max(0,math.min(#choices-8,offset+delta))
  paint()
 end
 for i=1,8 do
  items[i]=button(menu,4,-4-(i-1)*25,380,"",function()
   local key=choices[offset+i][1]
   menu:Hide()
   onChoose(key)
  end)
 end
 local up=button(menu,4,-205,185,"Назад",function() scroll(-8) end)
 local down=button(menu,195,-205,189,"Далее",function() scroll(8) end)
 menu:EnableMouseWheel(true)
 menu:SetScript("OnMouseWheel",function(_,d) scroll(-d) end)
 menu:Hide()
 local function picker(y,get,choose)
  local b
  b=button(frame,18,-y,394,"",function()
   if menu:IsShown() then menu:Hide() return end
   choices,offset,onChoose=get(),0,choose
   local pages=#choices>8
   up:SetShown(pages) down:SetShown(pages)
   menu:SetSize(388,pages and 234 or #choices*25+8)
   menu:ClearAllPoints()
   if y>240 then menu:SetPoint("BOTTOM",b,"TOP",0,1)
   else menu:SetPoint("TOP",b,"BOTTOM",0,-1) end
   paint()
   menu:Show()
  end)
  local arrow=b:CreateTexture(nil,"OVERLAY")
  arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
  arrow:SetSize(20,20)
  arrow:SetPoint("RIGHT",b,"RIGHT",-5,0)
  return b
 end
 local function sorted(map)
  local list={}
  for k,v in pairs(map) do list[#list+1]={k,v} end
  table.sort(list,function(a,b) return a[2]<b[2] end)
  return list
 end
 local function groupName(n) return "Специализация "..n..(n==group and "   •   текущая" or "") end
 local redraw,close,askDelete,rename
 local page=1
 local function selectSpec(n)
  spec=n
  local set=bucket(n)
  promote(set)
  chosen=set.selected
  page=1
  notify("")
 end
 local specButton=picker(94,function()
  local list={}
  for n=1,account.characters[player].groups do list[n]={n,groupName(n),class} end
  return list
 end,function(n) selectSpec(n) redraw(true) end)
 local current=line(135)
 local blank=line(225)
 blank:SetJustifyH("CENTER")
 blank:SetText("Создайте профиль или импортируйте готовый.")
 local function change(key)
  local set=bucket(spec)
  if key and not set.names[key] then return end
  chosen=key
  set.selected=key
  if spec==group then apply() end
  notify(spec~=group and "Включится при смене специализации." or
    (InCombatLockdown and InCombatLockdown() and "Изменения применятся после боя." or ""))
  redraw(true)
 end
 local rows={}
 for i=1,6 do
  rows[i]=button(frame,18,-160-(i-1)*30,394,"",function(self) change(self.profile) end)
  local row=rows[i]
  row:SetHeight(28)
  row.check=row:CreateTexture(nil,"OVERLAY")
  row.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
  row.check:SetVertexColor(.22,1,.22)
  row.check:SetSize(24,24)
  row.check:SetPoint("RIGHT",row,"RIGHT",-6,0)
  row:SetScript("OnDoubleClick",function(self,key)
   if key=="LeftButton" and self.profile then rename(self.profile) end
  end)
 end
 local back=button(frame,18,-343,39,"<",function() page=page-1 redraw() end)
 local forward=button(frame,373,-343,39,">",function() page=page+1 redraw() end)
 local pages=label(frame,184,-347,"")
 label(frame,18,-376,"Имя нового профиля")
 local name=field("AuraVisionProfileName",397,383)
 name:SetMaxLetters(42)
 local function create(kind,data,source)
  source=source or name
  local set=bucket(spec)
  local title=(source:GetText() or ""):match("^%s*(.-)%s*$")
  local function taken(v)
   for _,s in pairs(set.names) do if clean(s)==v then return true end end
  end
  if title=="" then
   local i=1
   repeat title=kind.." "..i i=i+1 until not taken(title)
  end
  if title:find("[%z\1-\31\127|]") or taken(title) then notify("Укажите другое имя профиля.") return end
  source:SetText("") source:ClearFocus()
  change(add(set,title,data))
  return true
 end
 local function newProfile() create("Профиль",empty()) end
 name:SetScript("OnEnterPressed",newProfile)
 button(frame,18,-431,193,"Создать",newProfile)
 local remove=button(frame,218,-431,194,"Удалить",function() if chosen then askDelete() end end)
 remove.face:SetColorTexture(.29,.07,.045,1)
 local modal=CreateFrame("Frame",nil,frame)
 modal:SetAllPoints(frame)
 modal:SetFrameStrata("FULLSCREEN_DIALOG")
 modal:EnableMouse(true)
 local dim=modal:CreateTexture(nil,"BACKGROUND")
 dim:SetAllPoints()
 dim:SetColorTexture(0,0,0,.68)
 local box=CreateFrame("Frame",nil,modal)
 box:SetSize(410,216)
 box:SetPoint("CENTER")
 local edge=box:CreateTexture(nil,"BACKGROUND")
 edge:SetAllPoints()
 edge:SetColorTexture(.62,.46,.23,1)
 local fill=box:CreateTexture(nil,"BORDER")
 fill:SetPoint("TOPLEFT",2,-2)
 fill:SetPoint("BOTTOMRIGHT",-2,2)
 fill:SetColorTexture(.09,.08,.07,1)
 local title=label(box,18,-17,"")
 local hint=label(box,18,-48,"")
 local text=field("AuraVisionProfileCode",70,362,box)
 text:SetMaxBytes(100000)
 local importName=field("AuraVisionImportName",103,208,box)
 importName:SetMaxLetters(42)
 local caption=label(box,246,-108,"Имя профиля")
 local errorText=label(box,18,-140,"")
 errorText:SetTextColor(1,.4,.3)
 local pendingDelete,renaming
 close=function()
  pendingDelete,renaming=nil,nil
  text:ClearFocus() importName:ClearFocus()
  text:SetText("") modal:Hide()
 end
 local confirm=button(box,18,-174,182,"Импортировать",function()
  if renaming then
   local set=bucket(spec)
   local value=importName:GetText():match("^%s*(.-)%s*$")
   if clean(value)=="" or value:find("[%z\1-\31\127|]") then
    errorText:SetText("Введите имя профиля.") return
   end
   for key,label in pairs(set.names) do
    if key~=renaming and clean(label)==clean(value) then
     errorText:SetText("В этой специализации уже есть такое имя.") return
    end
   end
   if set.names[renaming] then
    set.names[renaming]=value
    if P.active==renaming then P.displayName=value end
   end
   close()
   redraw(true)
   return
  end
  if pendingDelete then
   local key=pendingDelete
   close()
   local set=bucket(spec)
   if key~=chosen or not set.names[key] then return end
   set.names[key]=nil
   account.profiles[key]=nil
   change(nil)
   return
  end
  local ok,data=pcall(P.import,text:GetText())
  if not ok then errorText:SetText("Проверьте код профиля.") return end
  if create("Импорт",data,importName) then close()
  else errorText:SetText("Укажите другое имя профиля.") end
 end)
 button(box,210,-174,182,"Закрыть",close)
 text:SetScript("OnEscapePressed",close)
 importName:SetScript("OnEscapePressed",close)
 modal:Hide()
 local function open(importing)
  if not importing and not chosen then return end
  pendingDelete,renaming=nil,nil
  text:Show()
  local code=importing and "" or P.export(account.profiles[chosen])
  if #code>100000 then notify("Слишком большой профиль.") return end
  menu:Hide()
  name:ClearFocus()
  errorText:SetText("")
  title:SetText(importing and "Импорт профиля" or "Экспорт • "..clean(bucket(spec).names[chosen]))
  hint:SetText(importing and "Вставьте код профиля (Ctrl+V)" or "Скопируйте выделенный код (Ctrl+C)")
  confirm:SetText("Импортировать")
  confirm:SetShown(importing)
  caption:SetShown(importing)
  importName:SetShown(importing)
  importName:SetText("")
  modal:Show()
  text:SetText(code)
  text:SetFocus()
  if not importing then text:HighlightText() end
 end
 rename=function(key)
  local original=bucket(spec).names[key]
  if not original then return end
  menu:Hide()
  name:ClearFocus()
  renaming=key
  title:SetText("Переименовать профиль")
  hint:SetText("Введите новое имя и нажмите Enter.")
  text:Hide()
  errorText:SetText("")
  confirm:SetText("Сохранить")
  confirm:Show()
  caption:Show()
  importName:Show()
  modal:Show()
  importName:SetText(clean(original))
  importName:SetFocus()
  importName:HighlightText()
 end
 importName:SetScript("OnEnterPressed",function() confirm:Click() end)
 askDelete=function()
  menu:Hide()
  name:ClearFocus()
  pendingDelete=chosen
  title:SetText("Удалить профиль?")
  hint:SetText(clean(bucket(spec).names[chosen]))
  text:Hide() caption:Hide() importName:Hide()
  errorText:SetText("Удаление нельзя отменить.")
  confirm:SetText("Да, удалить")
  confirm:Show()
  modal:Show()
 end
 local export=button(frame,18,-475,193,"Экспорт",function() open(false) end)
 button(frame,218,-475,194,"Импорт",function() open(true) end)
 redraw=function(focus)
  local set=bucket(spec)
  local list=sorted(set.names)
  local max=math.max(1,math.ceil(#list/6))
  if focus then
   for i,item in ipairs(list) do if item[1]==chosen then page=math.ceil(i/6) end end
  end
  page=math.max(1,math.min(page,max))
  active:SetText(clean(player).."   •   "..account.classes[class].name)
  local color=RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
  if color then active:SetTextColor(color.r,color.g,color.b) end
  specButton:SetText(groupName(spec))
  specIcon(specButton,spec)
  tint(specButton,class,.22)
  current:SetText("Профили   •   "..#list..(not chosen and #list>0 and "     Профиль не выбран" or ""))
  blank:SetShown(#list==0)
  remove:SetEnabled(chosen~=nil)
  export:SetEnabled(chosen~=nil)
  for i,b in ipairs(rows) do
   local item=list[(page-1)*6+i]
   b:SetShown(item~=nil)
   b.profile=item and item[1]
   if item then
    local on=chosen==b.profile
    b:SetText(clean(item[2]))
    b.check:SetShown(on)
    tint(b,class,on and .42 or .1)
   end
  end
  pages:SetText(max>1 and page.." / "..max or "")
  back:SetShown(max>1) forward:SetShown(max>1)
  back:SetEnabled(page>1) forward:SetEnabled(page<max)
 end
 function P.show(show)
  local reset=show and (not frame:IsShown() or group~=lastGroup)
  if reset then
   menu:Hide() close()
   class=account.characters[player].class
   lastGroup=group
   selectSpec(group)
  end
  if show then redraw(reset) elseif frame:IsShown() then menu:Hide() close() end
  frame:SetShown(show)
 end
 frame:SetScript("OnHide",function() menu:Hide() name:ClearFocus() close() end)
 frame:Hide()
end
