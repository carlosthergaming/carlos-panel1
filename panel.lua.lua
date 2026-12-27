-- CARLOS PANEL | LocalScript: StarterPlayer > StarterPlayerScripts
-- Solo NPCs con Humanoid; nunca personajes de jugadores.
-- Insert: minimizar/restaurar | Supr: eliminar | V: Aim | F8: AutoDisparo
-- N: Triángulos | H: Chams | J: Aura | K: FOV | U: ESP | P: Radar
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local CAS = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local TextService = game:GetService("TextService")
local jugador = Players.LocalPlayer
local playerGui = jugador:WaitForChild("PlayerGui")
local Config = {
	Radar=true, RadarEscala=1.1, RadarAlcance=150, ESP=false, Aura=false,
	ImagenPanel=0, FOV=200, Distancia=300, Suavizado=1000, AutoDisparo=true,
	Prediccion=0, Triangulos=true, Chams=true, Cadencia=0.08,
}
local FONDO=Color3.fromRGB(24,22,26)
local CAJA=Color3.fromRGB(44,42,48)
local ROJO_PANEL=Color3.fromRGB(235,50,75)
local BLANCO=Color3.new(1,1,1)
local VERDE=Color3.fromRGB(0,255,90)
local ROJO=Color3.fromRGB(255,40,40)
local conexiones, refrescos, teclas = {}, {}, {}
local npcs, marcas, chams, cajas, puntos, piezasAura = {}, {}, {}, {}, {}, {}
local activo, objetivoFijo, ultimoDisparo, eliminado = false,nil,0,false
local esTactil=UIS.TouchEnabled and not UIS.KeyboardEnabled
local marcaAgua, mini, radar, dibujarOjo, dibujarOjoMini
local ACTION="CarlosPanelInsert"
local RENDER_AIM="CarlosPanelAimNPC"
local RENDER_ESP="CarlosPanelESP"
local function conectar(e,f)
	local c=e:Connect(f)
	table.insert(conexiones,c)
	return c
end
local function crear(clase,padre,props)
	local o=Instance.new(clase)
	for k,v in pairs(props or {}) do o[k]=v end
	o.Parent=padre
	return o
end
local function redondear(o,r)
	crear("UICorner",o,{CornerRadius=UDim.new(0,r or 8)})
	return o
end
local function texto(clase,padre,x,y,w,h,t,color)
	return redondear(crear(clase,padre,{
		Position=UDim2.fromOffset(x,y),Size=UDim2.fromOffset(w,h),
		BackgroundColor3=color or CAJA,BorderSizePixel=0,
		Font=Enum.Font.GothamBold,TextSize=12,TextColor3=BLANCO,Text=t,
	}),8)
end
local function pintar()
	if eliminado then return end
	for _,f in ipairs(refrescos) do f() end
end
local gui=crear("ScreenGui",playerGui,{Name="AimNPC",ZIndexBehavior=Enum.ZIndexBehavior.Sibling,ResetOnSpawn=false,DisplayOrder=5})
local capa=crear("ScreenGui",playerGui,{Name="AimNPCCirculo",IgnoreGuiInset=true,ResetOnSpawn=false,DisplayOrder=2})
local circulo=crear("Frame",capa,{
	AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),
	Size=UDim2.fromOffset(Config.FOV*2,Config.FOV*2),BackgroundTransparency=1,Visible=false,
})
crear("UICorner",circulo,{CornerRadius=UDim.new(1,0)})
crear("UIStroke",circulo,{Color=BLANCO})
-- Registro dinámico de NPCs
local function registrar(o)
	if o:IsA("Humanoid") and o.Parent and o.Parent:IsA("Model") then npcs[o]=o.Parent end
end
for _,o in ipairs(workspace:GetDescendants()) do registrar(o) end
conectar(workspace.DescendantAdded,registrar)
conectar(workspace.DescendantRemoving,function(o) npcs[o]=nil end)
local function esJugador(modelo)
	return modelo==jugador.Character or Players:GetPlayerFromCharacter(modelo)~=nil
end
local function esAliado(modelo)
	local a=modelo
	while a and a~=workspace do
		if a:GetAttribute("Aliado")==true or a.Name=="Aliados" then return true end
		a=a.Parent
	end
	return false
end
local function estaDerribado(h,m)
	return h.Health<=0 or h.PlatformStand or m:GetAttribute("Derribado")==true
end
local function valido(h,m,aliados)
	return h.Parent==m and m:IsDescendantOf(workspace) and not esJugador(m)
		and not estaDerribado(h,m) and (aliados or not esAliado(m))
end
local PARTES={"Head","UpperTorso","Torso","HumanoidRootPart"}
local function obtenerParte(m)
	for _,n in ipairs(PARTES) do
		local p=m:FindFirstChild(n)
		if p and p:IsA("BasePart") then return p end
	end
	return m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart")
end
local function esVisible(camara,p,m)
	local ignorar={}
	if jugador.Character then table.insert(ignorar,jugador.Character) end
	local parametros=RaycastParams.new()
	parametros.FilterType=Enum.RaycastFilterType.Exclude
	local origen=camara.CFrame.Position
	for _=1,10 do
		parametros.FilterDescendantsInstances=ignorar
		local r=workspace:Raycast(origen,p.Position-origen,parametros)
		if not r or r.Instance:IsDescendantOf(m) then return true end
		if not r.Instance:IsA("BasePart") or r.Instance.Transparency<.5 then return false end
		table.insert(ignorar,r.Instance)
	end
	return false
end
local function raizActual()
	return jugador.Character and jugador.Character:FindFirstChild("HumanoidRootPart")
end
local function buscarObjetivo(camara)
	local raiz=raizActual()
	if not raiz then return nil end
	local centro=camara.ViewportSize/2
	local function comprobar(p,m,limite)
		if not p or not p:IsA("BasePart") then return false end
		local d=(p.Position-raiz.Position).Magnitude
		if d>=limite then return false end
		local v,on=camara:WorldToViewportPoint(p.Position)
		return on and (Vector2.new(v.X,v.Y)-centro).Magnitude<=Config.FOV and esVisible(camara,p,m),d
	end
	if objetivoFijo and objetivoFijo.Parent then
		local m=objetivoFijo.Parent
		local h=m:FindFirstChildOfClass("Humanoid")
		if h and valido(h,m,false) and comprobar(objetivoFijo,m,Config.Distancia) then return objetivoFijo end
	end
	local mejor,menor=nil,Config.Distancia
	for h,m in pairs(npcs) do
		if valido(h,m,false) then
			local lista={}
			for _,n in ipairs(PARTES) do
				local p=m:FindFirstChild(n)
				if p then table.insert(lista,p) end
			end
			if #lista==0 then
				local p=obtenerParte(m)
				if p then table.insert(lista,p) end
			end
			for _,p in ipairs(lista) do
				local ok,d=comprobar(p,m,menor)
				if ok then mejor,menor=p,d;break end
			end
		end
	end
	return mejor
end
local function diagnosticar()
	local total=0
	for h,m in pairs(npcs) do
		if not esJugador(m) then
			total+=1
			local motivo=esAliado(m) and "aliado" or h.Health<=0 and "sin vida"
				or h.PlatformStand and "PlatformStand" or m:GetAttribute("Derribado")==true and "derribado"
				or not obtenerParte(m) and "sin piezas"
			if motivo then print("[AimNPC] Ignora a "..m:GetFullName()..": "..motivo) end
		end
	end
	print("[AimNPC] NPCs detectados:",total)
end
local function cambiar()
	activo=not activo
	circulo.Visible=activo
	if not activo then objetivoFijo=nil else diagnosticar() end
	pintar()
end
RunService:BindToRenderStep(RENDER_AIM,Enum.RenderPriority.Camera.Value+1,function(dt)
	if eliminado or not activo then return end
	local camara=workspace.CurrentCamera
	local personaje=jugador.Character
	if not camara or not personaje then return end
	local objetivo=buscarObjetivo(camara)
	objetivoFijo=objetivo
	if not objetivo then return end
	local meta=CFrame.lookAt(camara.CFrame.Position,objetivo.Position+objetivo.AssemblyLinearVelocity*Config.Prediccion)
	camara.CFrame=camara.CFrame:Lerp(meta,1-math.exp(-Config.Suavizado*dt))
	local tool=personaje:FindFirstChildOfClass("Tool")
	if Config.AutoDisparo and tool and camara.CFrame.LookVector:Dot(meta.LookVector)>.9998 and os.clock()-ultimoDisparo>=Config.Cadencia then
		ultimoDisparo=os.clock()
		tool:Activate()
	end
end)
local function quitar(t,h)
	if t[h] then t[h]:Destroy();t[h]=nil end
end
local espera=0
conectar(RunService.Heartbeat,function(dt)
	espera+=dt
	if espera<.1 then return end
	espera=0
	for h in pairs(marcas) do if not npcs[h] then quitar(marcas,h) end end
	for h in pairs(chams) do if not npcs[h] then quitar(chams,h) end end
	local camara,raiz=workspace.CurrentCamera,raizActual()
	if not camara or not raiz then return end
	for h,m in pairs(npcs) do
		local p=obtenerParte(m)
		if not p or not valido(h,m,false) then
			quitar(marcas,h);quitar(chams,h)
		else
			local disparable=(p.Position-raiz.Position).Magnitude<Config.Distancia and esVisible(camara,p,m)
			local color=disparable and VERDE or ROJO
			if Config.Triangulos then
				local b=marcas[h]
				if not b then
					b=crear("BillboardGui",playerGui,{Name="MarcaNPC",Size=UDim2.fromOffset(20,20),StudsOffsetWorldSpace=Vector3.new(0,2.2,0),AlwaysOnTop=true,ResetOnSpawn=false})
					crear("TextLabel",b,{Name="Triangulo",Size=UDim2.fromScale(1,1),BackgroundTransparency=1,Text="▼",TextScaled=true,TextStrokeTransparency=0})
					marcas[h]=b
				end
				b.Adornee=p;b.Triangulo.TextColor3=color;b:SetAttribute("Disparable",disparable)
				local s=activo and objetivoFijo and objetivoFijo.Parent==m and 32 or 20
				b.Size=UDim2.fromOffset(s,s)
			else quitar(marcas,h) end
			if Config.Chams then
				local c=chams[h]
				if not c then
					c=crear("Highlight",playerGui,{Name="ChamsNPC",DepthMode=Enum.HighlightDepthMode.AlwaysOnTop,FillTransparency=.55,OutlineColor=BLANCO})
					chams[h]=c
				end
				c.Adornee=m;c.FillColor=color;c:SetAttribute("Disparable",disparable)
			else quitar(chams,h) end
		end
	end
end)
-- Panel, pestañas y controles
local marco=redondear(crear("Frame",gui,{
	AnchorPoint=Vector2.new(0,.5),Position=UDim2.new(0,12,.5,0),
	Size=UDim2.fromOffset(400,350),BackgroundColor3=FONDO,Active=true,
	BorderSizePixel=0,
}),14)
crear("UIStroke",marco,{Color=ROJO_PANEL,Thickness=2})
local fondoOjo=crear("Frame",marco,{
	Position=UDim2.fromOffset(0,40),Size=UDim2.fromOffset(400,290),BackgroundColor3=Color3.fromRGB(3,2,3),BorderSizePixel=0,ClipsDescendants=true,ZIndex=1,
})
local interfaz=crear("Frame",marco,{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,ZIndex=3})
local paginas,pestanas={},{}
local function abrir(nombre)
	for k,p in pairs(paginas) do p.Visible=k==nombre;pestanas[k].BackgroundColor3=k==nombre and ROJO_PANEL or CAJA end
end
for i,n in ipairs({"Aim","Visual","Ajustes","Radar"}) do
	pestanas[n]=texto("TextButton",interfaz,10,10+i*40,90,34,n)
	paginas[n]=crear("Frame",interfaz,{Position=UDim2.fromOffset(110,50),Size=UDim2.fromOffset(280,264),BackgroundTransparency=1})
	conectar(pestanas[n].Activated,function() abrir(n) end)
end
texto("TextLabel",interfaz,10,320,380,22,esTactil and "−: minimizar  |  X: borrar" or "Insert o −: minimizar  |  Supr o X: borrar",FONDO).TextSize=11
local function interruptor(pagina,fila,nombre,tecla,leer,accion)
	local boton=texto("TextButton",paginas[pagina],0,fila*48,280,42,"")
	local etiqueta=texto("TextLabel",boton,12,0,180,42,esTactil and nombre or nombre.."  ["..tecla.Name.."]")
	etiqueta.BackgroundTransparency=1;etiqueta.TextXAlignment=Enum.TextXAlignment.Left
	local pista=texto("TextLabel",boton,200,9,68,24,"")
	pista:FindFirstChildOfClass("UICorner").CornerRadius=UDim.new(1,0)
	local bola=redondear(crear("Frame",pista,{Size=UDim2.fromOffset(18,18),BackgroundColor3=BLANCO,BorderSizePixel=0}),9)
	table.insert(refrescos,function()
		local on=leer()
		pista.Text=on and "ON     " or "     OFF"
		pista.BackgroundColor3=on and Color3.fromRGB(40,180,100) or Color3.fromRGB(90,88,96)
		bola.Position=UDim2.fromOffset(on and 47 or 3,3)
	end)
	local function ejecutar() accion();pintar() end
	conectar(boton.Activated,ejecutar);teclas[tecla]=ejecutar
end
local arrastrando=nil
local function deslizador(pagina,fila,nombre,clave,minimo,maximo)
	local caja=texto("TextLabel",paginas[pagina],0,fila*56,280,50,"")
	caja.TextYAlignment=Enum.TextYAlignment.Top
	local barra=texto("TextButton",caja,14,30,252,8,"",FONDO)
	barra.AutoButtonColor=false
	local relleno=texto("TextLabel",barra,0,0,0,8,"",ROJO_PANEL)
	local function mover(x)
		Config[clave]=math.floor(minimo+(maximo-minimo)*math.clamp((x-barra.AbsolutePosition.X)/math.max(1,barra.AbsoluteSize.X),0,1)+.5)
		pintar()
	end
	conectar(barra.InputBegan,function(input)
		if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
			arrastrando=mover;mover(input.Position.X)
		end
	end)
	table.insert(refrescos,function()
		caja.Text=nombre..": "..Config[clave]
		relleno.Size=UDim2.fromScale((Config[clave]-minimo)/(maximo-minimo),1)
	end)
end
local function toggle(clave) return function() Config[clave]=not Config[clave] end end
local function leer(clave) return function() return Config[clave] end end
interruptor("Aim",0,"AIM",Enum.KeyCode.V,function() return activo end,cambiar)
interruptor("Aim",1,"AUTODISPARO",Enum.KeyCode.F8,leer("AutoDisparo"),toggle("AutoDisparo"))
interruptor("Visual",0,"TRIÁNGULOS",Enum.KeyCode.N,leer("Triangulos"),toggle("Triangulos"))
interruptor("Visual",1,"CHAMS",Enum.KeyCode.H,leer("Chams"),toggle("Chams"))
interruptor("Visual",2,"RGB GOKU AURA",Enum.KeyCode.J,leer("Aura"),toggle("Aura"))
interruptor("Visual",4.4,"ESP CS2",Enum.KeyCode.U,leer("ESP"),toggle("ESP"))
interruptor("Radar",0,"RADAR",Enum.KeyCode.P,leer("Radar"),toggle("Radar"))
deslizador("Ajustes",0,esTactil and "Tamaño del círculo" or "Tamaño del círculo [K]","FOV",50,500)
deslizador("Ajustes",1,"Distancia","Distancia",50,1000)
table.insert(refrescos,function() circulo.Size=UDim2.fromOffset(Config.FOV*2,Config.FOV*2) end)
teclas[Enum.KeyCode.K]=function() Config.FOV=Config.FOV>=500 and 50 or math.min(Config.FOV+50,500);pintar() end
local info=redondear(crear("ScrollingFrame",paginas.Ajustes,{
	Position=UDim2.fromOffset(0,112),Size=UDim2.fromOffset(280,154),BackgroundColor3=CAJA,
	BorderSizePixel=0,ScrollBarThickness=4,CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y,
}),8)
crear("TextLabel",info,{
	Position=UDim2.fromOffset(8,4),Size=UDim2.new(1,-20,0,0),AutomaticSize=Enum.AutomaticSize.Y,
	BackgroundTransparency=1,Font=Enum.Font.Gotham,TextSize=11,TextColor3=BLANCO,TextWrapped=true,
	TextXAlignment=Enum.TextXAlignment.Left,TextYAlignment=Enum.TextYAlignment.Top,
	Text="INFORMACIÓN Y SEGURIDAD: Este panel ha sido creado por Cxrlosther14, a quien puedes encontrar en TikTok con el mismo nombre de usuario. Cualquier intento de crackeo, descifrado de código, modificación no autorizada o vulneración del sistema de seguridad podrá ser motivo de bloqueo permanente. Respeta el trabajo del desarrollador y utiliza el panel de manera responsable.",
})
-- Aura RGB, colores y rayos
local colorElegido,raizConAura=nil,nil
local muestras={}
local titAura=texto("TextLabel",paginas.Visual,0,146,280,20,"Color del aura")
titAura.BackgroundTransparency=1
local opciones={false, BLANCO,Color3.fromRGB(255,220,40),Color3.fromRGB(40,170,255),Color3.fromRGB(255,40,40),Color3.fromRGB(60,255,100),Color3.fromRGB(170,70,255),Color3.fromRGB(255,90,200)}
for i,c in ipairs(opciones) do
	local muestra=texto("TextButton",paginas.Visual,(i-1)*35,172,30,30,c and "" or "RGB",c or CAJA)
	muestra.TextSize=10
	muestras[i]=crear("UIStroke",muestra,{Color=BLANCO,Thickness=2,ApplyStrokeMode=Enum.ApplyStrokeMode.Border,Enabled=not c})
	conectar(muestra.Activated,function()
		colorElegido=c or nil
		for j,m in ipairs(muestras) do m.Enabled=j==i end
		Config.Aura=true;pintar()
	end)
end
local rayitos,ultimoRayito={},0
local function quitarAura()
	for _,p in ipairs(piezasAura) do p:Destroy() end
	table.clear(piezasAura);table.clear(rayitos);raizConAura=nil
end
local function ponerAura(personaje,raiz)
	quitarAura();raizConAura=raiz
	for i=1,6 do
		local ps={}
		for j=1,4 do ps[j]=crear("Attachment",raiz,{});table.insert(piezasAura,ps[j]) end
		for j=1,3 do table.insert(piezasAura,crear("Beam",raiz,{
			Attachment0=ps[j],Attachment1=ps[j+1],Width0=.07,Width1=.05,FaceCamera=true,LightEmission=1,Transparency=NumberSequence.new(.25),
		})) end
		rayitos[i]=ps
	end
	local function llama(t,v,s,c)
		table.insert(piezasAura,crear("ParticleEmitter",raiz,{
			Texture="rbxasset://textures/particles/fire_main.dds",LightEmission=1,Rate=c,LockedToPart=true,
			Orientation=Enum.ParticleOrientation.FacingCameraWorldUp,ZOffset=-1,Lifetime=NumberRange.new(v*.6,v),
			Speed=NumberRange.new(s*.6,s),EmissionDirection=Enum.NormalId.Top,SpreadAngle=Vector2.new(14,14),
			Size=NumberSequence.new({NumberSequenceKeypoint.new(0,t),NumberSequenceKeypoint.new(1,0)}),
			Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,.82),NumberSequenceKeypoint.new(1,1)}),
		}))
	end
	llama(2.2,.6,8,22);llama(.35,.8,14,14)
	table.insert(piezasAura,crear("PointLight",raiz,{Range=10,Brightness=1}))
	table.insert(piezasAura,crear("Highlight",personaje,{FillTransparency=1,OutlineTransparency=.35,DepthMode=Enum.HighlightDepthMode.Occluded}))
end
conectar(RunService.RenderStepped,function()
	local raiz=raizActual()
	if not Config.Aura or not raiz then if raizConAura then quitarAura() end;return end
	if raiz~=raizConAura then ponerAura(jugador.Character,raiz) end
	local ahora=os.clock()
	if ahora-ultimoRayito>=.08 then
		ultimoRayito=ahora
		for _,ps in ipairs(rayitos) do
			local a=math.random()*2*math.pi
			local lado=Vector3.new(math.cos(a),0,math.sin(a))*2.2
			local h=math.random(-25,15)/10
			for j,p in ipairs(ps) do p.Position=lado+Vector3.new(math.random(-5,5)/10,h+j*.5,math.random(-5,5)/10) end
		end
	end
	local c=colorElegido or Color3.fromHSV((ahora*.6)%1,1,1)
	for _,p in ipairs(piezasAura) do
		if p:IsA("ParticleEmitter") or p:IsA("Beam") then p.Color=ColorSequence.new(c)
		elseif p:IsA("PointLight") then p.Color=c elseif p:IsA("Highlight") then p.OutlineColor=c end
	end
end)
-- ESP: caja, vida, nombre y distancia
local function crearESP()
	local caja=crear("Frame",capa,{BackgroundTransparency=1,Visible=false})
	crear("UIStroke",caja,{Color=Color3.new(0,0,0),Thickness=3,LineJoinMode=Enum.LineJoinMode.Miter})
	local dentro=crear("Frame",caja,{Size=UDim2.fromScale(1,1),BackgroundTransparency=1})
	local linea=crear("UIStroke",dentro,{Thickness=1.5,LineJoinMode=Enum.LineJoinMode.Miter})
	local function rotulo(pos,ancla)
		return crear("TextLabel",caja,{AnchorPoint=ancla,Position=pos,Size=UDim2.fromOffset(120,14),BackgroundTransparency=1,Font=Enum.Font.Code,TextSize=12,TextColor3=BLANCO,TextStrokeTransparency=0})
	end
	local f=crear("Frame",caja,{Position=UDim2.fromOffset(-8,-1),Size=UDim2.new(0,4,1,2),BackgroundColor3=Color3.new(0,0,0),BorderSizePixel=0})
	local vida=crear("Frame",f,{AnchorPoint=Vector2.new(0,1),BorderSizePixel=0})
	return {caja=caja,linea=linea,vida=vida,visible=false,revisado=0,
		nombre=rotulo(UDim2.new(.5,0,0,-3),Vector2.new(.5,1)),distancia=rotulo(UDim2.new(.5,0,1,3),Vector2.new(.5,0))}
end
local function rectangulo(c,m)
	local cf,tam=m:GetBoundingBox()
	local mitad=tam/2
	local x1,y1,x2,y2=math.huge,math.huge,-math.huge,-math.huge
	for x=-1,1,2 do for y=-1,1,2 do for z=-1,1,2 do
		local p=c:WorldToViewportPoint(cf:PointToWorldSpace(mitad*Vector3.new(x,y,z)))
		if p.Z<=0 then return nil end
		x1,y1,x2,y2=math.min(x1,p.X),math.min(y1,p.Y),math.max(x2,p.X),math.max(y2,p.Y)
	end end end
	return x1,y1,x2,y2
end
RunService:BindToRenderStep(RENDER_ESP,Enum.RenderPriority.Camera.Value+2,function()
	for h,e in pairs(cajas) do
		if not npcs[h] then e.caja:Destroy();cajas[h]=nil else e.caja.Visible=false end
	end
	local c=workspace.CurrentCamera
	if not Config.ESP or not c then return end
	for h,m in pairs(npcs) do
		if not valido(h,m,false) then continue end
		local p=obtenerParte(m)
		if not p then continue end
		local d=(p.Position-c.CFrame.Position).Magnitude
		if d>Config.Distancia then continue end
		local x1,y1,x2,y2=rectangulo(c,m)
		if not x1 then continue end
		local e=cajas[h]
		if not e then e=crearESP();cajas[h]=e end
		if os.clock()-e.revisado>.1 then e.revisado=os.clock();e.visible=esVisible(c,p,m) end
		local salud=math.clamp(h.Health/math.max(h.MaxHealth,1),0,1)
		e.caja.Position=UDim2.fromOffset(x1,y1);e.caja.Size=UDim2.fromOffset(x2-x1,y2-y1)
		e.linea.Color=e.visible and VERDE or ROJO
		e.vida.Position=UDim2.new(0,1,1,-1);e.vida.Size=UDim2.new(0,2,salud,-2);e.vida.BackgroundColor3=ROJO:Lerp(VERDE,salud)
		e.nombre.Text=m.Name;e.distancia.Text=math.floor(d).." studs";e.caja.Visible=true
	end
end)
-- Marca de agua, vidrio y rayos
marcaAgua=crear("ScreenGui",playerGui,{Name="AimNPCMarca",ResetOnSpawn=false,DisplayOrder=10,ZIndexBehavior=Enum.ZIndexBehavior.Sibling})
local function ponerRayos(padre,w,h,r,n)
	local rx,ry=w-2*r,h-2*r
	local arco=math.pi*r/2
	local per=2*rx+2*ry+4*arco
	local lados={
		{rx,Vector2.new(r,0),Vector2.new(1,0),Vector2.new(w-r,r),-90},
		{ry,Vector2.new(w,r),Vector2.new(0,1),Vector2.new(w-r,h-r),0},
		{rx,Vector2.new(w-r,h),Vector2.new(-1,0),Vector2.new(r,h-r),90},
		{ry,Vector2.new(0,h-r),Vector2.new(0,-1),Vector2.new(r,r),180},
	}
	local function puntoBorde(d)
		d%=per
		for _,l in ipairs(lados) do
			local largo,inicio,dir,centro,angulo=table.unpack(l)
			if d<=largo then return inicio+dir*d,Vector2.new(dir.Y,-dir.X) end
			d-=largo
			if d<=arco then
				local a=math.rad(angulo+90*d/arco)
				local normal=Vector2.new(math.cos(a),math.sin(a))
				return centro+normal*r,normal
			end
			d-=arco
		end
		return Vector2.new(r,0),Vector2.new(0,-1)
	end
	local rayos={}
	for i=1,n do
		rayos[i]={}
		for j=1,8 do
			local p=crear("Frame",padre,{AnchorPoint=Vector2.new(.5,.5),BorderSizePixel=0,ZIndex=3,BackgroundColor3=Color3.fromRGB(255,225,230),BackgroundTransparency=(8-j)/8*.7})
			crear("UIStroke",p,{Color=Color3.fromRGB(255,20,45),Thickness=1.5,Transparency=(8-j)/8*.8})
			rayos[i][j]=p
		end
	end
	local ultimo=0
	conectar(RunService.RenderStepped,function()
		local t=os.clock()
		if t-ultimo<.03 then return end
		ultimo=t
		if not padre:IsDescendantOf(playerGui) then return end
		for i,rayo in ipairs(rayos) do
			local base=t*140+(i-1)*per/n
			local anterior=puntoBorde(base)
			for j,tramo in ipairs(rayo) do
				local pos,normal=puntoBorde(base+j*7)
				local salto=j==8 and 0 or (j%2==0 and 1 or -1)*math.random(10,50)/10
				local siguiente=pos+normal*salto
				local delta=siguiente-anterior
				local medio=(anterior+siguiente)/2
				tramo.Position=UDim2.fromOffset(medio.X,medio.Y)
				tramo.Size=UDim2.fromOffset(delta.Magnitude,1.5)
				tramo.Rotation=math.deg(math.atan2(delta.Y,delta.X))
				anterior=siguiente
			end
		end
	end)
end
local function vidrioNeon(padre,w,h,n)
	local f=redondear(crear("Frame",padre,{Size=UDim2.fromOffset(w,h),BackgroundColor3=Color3.fromRGB(200,215,235),BackgroundTransparency=.72,BorderSizePixel=0}),14)
	crear("UIGradient",f,{Rotation=90,Color=ColorSequence.new({
		ColorSequenceKeypoint.new(0,BLANCO),ColorSequenceKeypoint.new(.5,Color3.fromRGB(70,75,95)),ColorSequenceKeypoint.new(1,Color3.fromRGB(160,165,190)),
	})})
	local neon=crear("UIStroke",f,{Color=Color3.fromRGB(255,20,45),Thickness=2})
	conectar(RunService.RenderStepped,function() neon.Transparency=.6*(1-(math.sin(os.clock()*4)+1)/2) end)
	ponerRayos(f,w,h,14,n)
	return f
end
local vidrio=vidrioNeon(marcaAgua,570,46,4)
vidrio.AnchorPoint=Vector2.new(.5,0)
vidrio.Position=UDim2.new(.5,0,0,4)
local halo=redondear(crear("Frame",vidrio,{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.new(1,6,1,6),BackgroundTransparency=1}),18)
local resplandor=crear("UIStroke",halo,{Color=Color3.fromRGB(255,20,45),Thickness=4})
local function dato(x,y,w,t)
	return crear("TextLabel",vidrio,{Position=UDim2.fromOffset(x,y),Size=UDim2.fromOffset(w,20),BackgroundTransparency=1,Font=Enum.Font.GothamBold,TextSize=11,TextColor3=BLANCO,TextStrokeTransparency=.4,Text=t,ZIndex=4})
end
dato(115,4,140,"TikTok: Cxrlosther14")
dato(259,4,200,"Colaboradora: TikTok: fsvalen_1")
local reloj=dato(14,23,100,"")
dato(116,23,80,"Acceso: Vip+")
dato(198,23,100,"Proceso: Activo")
local estado=redondear(crear("Frame",vidrio,{Position=UDim2.fromOffset(300,29),Size=UDim2.fromOffset(8,8),BackgroundColor3=Color3.fromRGB(60,255,120),BorderSizePixel=0}),4)
local brilloPunto=crear("UIStroke",estado,{Color=estado.BackgroundColor3,Thickness=3})
local equipo=dato(314,23,154,"")
local textoFPS=dato(470,23,72,"FPS: --")
local bolaFPS=redondear(crear("Frame",vidrio,{Position=UDim2.fromOffset(546,29),Size=UDim2.fromOffset(8,8),BackgroundColor3=Color3.fromRGB(150,150,150),BorderSizePixel=0}),4)
local brilloFPS=crear("UIStroke",bolaFPS,{Color=bolaFPS.BackgroundColor3,Thickness=2,Transparency=.5})
local escala=crear("UIScale",vidrio,{})
local escalaPanel=crear("UIScale",marco,{})
local cuadros,inicioConteo=0,os.clock()
local function detectarDispositivo()
	if GuiService:IsTenFootInterface() then return "Consola" end
	if esTactil then
		local c=workspace.CurrentCamera
		return c and math.min(c.ViewportSize.X,c.ViewportSize.Y)>600 and "Tablet" or "Móvil"
	end
	return "PC"
end
conectar(RunService.RenderStepped,function()
	local t=os.clock()
	cuadros+=1
	local pasado=t-inicioConteo
	if pasado>=.5 then
		local fps=math.floor(cuadros/pasado+.5)
		cuadros,inicioConteo=0,t
		local color=fps<30 and Color3.fromRGB(255,50,50) or fps<50 and Color3.fromRGB(255,215,40) or Color3.fromRGB(60,255,120)
		textoFPS.Text="FPS: "..fps;bolaFPS.BackgroundColor3=color;brilloFPS.Color=color
	end
	local pulso=(math.sin(t*4)+1)/2
	resplandor.Transparency=1-.5*pulso;brilloPunto.Transparency=1-.7*pulso
	reloj.Text="Hora: "..os.date("%I:%M %p"):gsub("^0",""):lower()
	equipo.Text="Dispositivo: "..detectarDispositivo()
	local c=workspace.CurrentCamera
	if c then
		local p=c.ViewportSize
		escala.Scale=math.clamp((p.X-16)/582,.2,1)
		escalaPanel.Scale=math.clamp(math.min((p.X-24)/400,(p.Y-120)/350),.2,1)
	end
end)
-- Cabecera del panel
local cabecera=vidrioNeon(interfaz,400,38,3)
local titulo=texto("TextLabel",cabecera,0,0,400,38,"◆ CARLOS PANEL")
titulo.BackgroundTransparency=1;titulo.TextSize=16;titulo.ZIndex=4;titulo.Active=true
local minimizar=texto("TextButton",cabecera,314,6,36,26,"−",FONDO)
minimizar.TextSize=20;minimizar.ZIndex=5
local cerrar=texto("TextButton",cabecera,356,6,36,26,"X",FONDO)
cerrar.ZIndex=5
if Config.ImagenPanel~=0 then
	redondear(crear("ImageLabel",cabecera,{Position=UDim2.fromOffset(8,4),Size=UDim2.fromOffset(30,30),Image="rbxthumb://type=Asset&id="..Config.ImagenPanel.."&w=420&h=420",BackgroundTransparency=1,ScaleType=Enum.ScaleType.Crop,ZIndex=5}),15)
end
-- RADAR
radar=redondear(crear("Frame",marcaAgua,{Position=UDim2.fromOffset(12,60),Size=UDim2.fromOffset(150,172),BackgroundColor3=FONDO,BackgroundTransparency=.15,Active=true,BorderSizePixel=0}),14)
crear("UIStroke",radar,{Color=ROJO_PANEL,Thickness=2})
crear("UIScale",radar,{Scale=Config.RadarEscala})
texto("TextLabel",radar,0,0,150,22,"◆ RADAR",ROJO_PANEL)
local mapa=redondear(crear("Frame",radar,{Position=UDim2.fromOffset(7,28),Size=UDim2.fromOffset(136,136),BackgroundColor3=CAJA,ClipsDescendants=true}),68)
for _,s in ipairs({UDim2.new(1,0,0,1),UDim2.new(0,1,1,0)}) do
	crear("Frame",mapa,{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=s,BackgroundColor3=BLANCO,BackgroundTransparency=.8,BorderSizePixel=0})
end
local function punto(color,s)
	return redondear(crear("Frame",mapa,{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromOffset(s,s),BackgroundColor3=color,BorderSizePixel=0,ZIndex=2}),s)
end
punto(BLANCO,8)
table.insert(refrescos,function() radar.Visible=Config.Radar end)
conectar(RunService.RenderStepped,function()
	for h,p in pairs(puntos) do
		if not npcs[h] then quitar(puntos,h) else p.Visible=false end
	end
	local c,raiz=workspace.CurrentCamera,raizActual()
	if not Config.Radar or not c or not raiz then return end
	local derecha=c.CFrame.RightVector*Vector3.new(1,0,1)
	if derecha.Magnitude<.01 then return end
	derecha=derecha.Unit
	local frente=Vector3.new(derecha.Z,0,-derecha.X)
	for h,m in pairs(npcs) do
		if not valido(h,m,true) then continue end
		local cuerpo=m:FindFirstChild("HumanoidRootPart") or obtenerParte(m)
		if not cuerpo then continue end
		local rel=(cuerpo.Position-raiz.Position)/Config.RadarAlcance
		local x,y=rel:Dot(derecha),rel:Dot(frente)
		if x*x+y*y>1 then continue end
		local p=puntos[h]
		if not p then p=punto(ROJO,7);puntos[h]=p end
		p.BackgroundColor3=esAliado(m) and Color3.fromRGB(40,150,255) or ROJO
		p.Position=UDim2.fromScale(.5+x*.5,.5-y*.5);p.Visible=true
	end
end)
-- ===== OJO REALISTA ASCII =====
-- Una sola función de dibujo compartida por fondo e icono. La geometría mantiene
-- la proporción del ojo grande. El icono usa el mismo patrón de fibras y piel,
-- sin rectángulo, vidrio, neon, UIStroke, ni texto de botón.
local function crearRenderizadorOjo()
	local sin,cos,exp,abs=math.sin,math.cos,math.exp,math.abs
	local floor,min,max,sqrt,PI=math.floor,math.min,math.max,math.sqrt,math.pi
	local TS,ANCHO,ALTO,R=8,400,290,165
	local cw=TextService:GetTextSize(string.rep("#",100),TS,Enum.Font.Code,Vector2.new(10000,100)).X/100
	cw=max(1,cw)
	local cols,rows=floor(ANCHO/cw),floor(ALTO/TS)
	local dy=TS/R
	local function lim(t) return min(1,max(0,t)) end
	local function suave(a,b,x) local v=lim((x-a)/(b-a));return v*v*(3-2*v) end
	local function campana(x) return exp(-x*x) end
	local function ruido(x,y) return math.clamp(math.noise(x,y,.37)*1.5,-1,1) end
	local function fbm(x,y)
		return .57*ruido(x,y)+.29*ruido(2.17*x+16,2.1*y+19)+.14*ruido(5.1*x-31,5*y)
	end
	local ANG,RAD=256,48
	local irisLuz,irisBlanco={},{}
	for a=0,ANG-1 do
		local th=(a/ANG-.5)*2*PI
		local sx,sy=cos(th),sin(th)
		local jitter,largo,orilla=ruido(sx*6,sy*6+14),ruido(sx*14+8,sy*14+14),ruido(sx*32+32,sy*32+14)
		for r=0,RAD-1 do
			local v=r/(RAD-1)
			local u=th+.022*jitter+.005*sin(8*v+th*13)+.017*largo*v
			local x,y=cos(u),sin(u)
			local fibra=ruido(x*47+v*1.9,y*47+v*2.7)
			local fina=ruido(x*111-v*2,y*111+v*3)
			local grano=fbm(92*sx+v*17,92*sy+v*13)
			local surco=sin(u*29+1.14*ruido(sx*9+22,sy*9+14)+.55*sin(13*u+1.8*v))
			local rayo=.48+.34*surco+.093*fibra+.12*largo+.048*grano+.042*fina
			local cresta=v+.068*orilla+.048*grano+.028*fibra
			local luz=.968-.073*v+.106*fina+.12*grano+.085*fibra+.04*sin(cresta*41)
			local rojo=v<rayo+.06*orilla
			if rojo then
				luz=.683+.165*fibra+.155*fina+.16*grano-.13*surco+.085*cos(30*cresta)
				luz=luz*(.6+.49*suave(.025,.32,cresta))+.23*campana((cresta-.13)*31)
			end
			luz*=(.36+.64*suave(.008,.072,v))*(1-.94*suave(.895,.995,v+.011*grano))
			irisLuz[r*ANG+a]=lim(luz);irisBlanco[r*ANG+a]=not rojo
		end
	end
	local S,H=310,160
	local venas,azar={},Random.new(1729)
	local function vena(x,y,ang,largo,grosor,nivel)
		local inicial,ramas=ang,0
		for i=0,floor(largo)-1 do
			ang+=.25*(azar:NextNumber()-.5)+.065*(inicial-ang)
			x+=cos(ang);y+=sin(ang)
			local peso=grosor*(1-i/largo)^.72
			for j=-1,1 do for k=-1,1 do
				local a,b=floor(x)+j,floor(y)+k
				if a>=0 and a<S and b>=0 and b<H then
					local d=(a-x)^2+(b-y)^2
					local n=b*S+a
					venas[n]=max(venas[n] or 0,peso*exp(-d/(.5+peso*.6)))
				end
			end end
			if nivel>0 and i>largo*.16 and ramas<3 and azar:NextNumber()<.06 then
				local giro=(azar:NextNumber()<.5 and -1 or 1)*(.22+.54*azar:NextNumber())
				vena(x,y,ang+giro,largo*(.24+.4*azar:NextNumber()),peso*.8,nivel-1)
				ramas+=1
			end
		end
	end
	for _,s in ipairs({-1,1}) do
		for i=0,20 do
			local y=(i/20-.5)*245
			vena(S/2+s*(128+azar:NextNumber()*18),H/2+y/2,
				(s==1 and PI or 0)+s*(y*.0015+(azar:NextNumber()-.5)*.75),
				44+azar:NextNumber()*84,.49+.64*azar:NextNumber(),2)
		end
	end
	local function piel(x,d,arriba)
		local q=arriba and 1 or -1
		local lado=suave(.75,1.24,abs(x))
		local y=d*q+.07*x
		local deforma=fbm(6*x+27,7*y)
		local w=d+.046*deforma+.014*ruido(13*x,15*y)
		local poros=fbm(27*x+q*9,38*y+2*deforma)
		local grano=ruido(94*x+q*5,97*y)
		local veta=fbm(17*x+q*3*d,7*y)
		local cubre=fbm(5*x+q*19,9*y+1.6*deforma)
		local bulto=arriba and .146 or .153
		local parpado=campana((w-bulto)*8.5)
		local borde=campana((d-.027)*65)
		local pliegue=campana((w-bulto-.11)*31)
		local foco=arriba and (.27+.82*campana((x-.22)*2.05)) or (.32+.84*campana((x+.24)*1.93))
		local brillo=.61*parpado*foco+.4*cubre+.42*poros+.23*grano+.15*veta+.2*borde
		local chispa=suave(.47,.72,brillo)*suave(.028,.087,d)*(1-suave(.235,.44,w))
		local sombra=.106+.12*veta+.198*poros+.092*grano+.118*cubre+.083*parpado-.11*pliegue
		local mascara=(1-.94*lado)*(1-suave(.23,.67,w))*(1-.74*campana((d-.004)*59))
		if chispa>.27 then return (.24+.71*chispa)*mascara,true end
		return (sombra+.164*parpado*foco+.155*borde)*mascara,false
	end
	local filasPiel=math.ceil(.78/dy)+2
	local X,arribaBase,abajoBase,pielArriba,pielAbajo,sal,mota={},{},{},{},{},{},{}
	for i=1,cols do
		local x=(i-.5-cols/2)*cw/R
		X[i]=x
		local arco=max(0,1-x*x)
		local incl=-.048*x+.023*sin(4*x)+.024*campana(9*(x+.92))
		arribaBase[i]=incl-.459*arco^.93*(1+.105*x)
		abajoBase[i]=incl+.375*arco^.84*(1-.083*x)
		pielArriba[i],pielAbajo[i]={},{}
		for j=0,filasPiel-1 do
			local d=j*dy+.26*max(0,abs(x)-1)
			pielArriba[i][j]={piel(x,d,true)}
			pielAbajo[i][j]={piel(x,d,false)}
		end
		for j=1,rows do
			local y=(j-.5-rows/2)*dy
			local n=(j-1)*cols+i
			sal[n]=azar:NextNumber()
			mota[n]=.55*ruido(17*x,24*y)+.27*ruido(42*x,58*y)+.18*ruido(95*x,100*y)
		end
	end
	local familias={[[.'`,]],":;.-","-~:=","+<>!","*/|i","vtxr","xsza","o0ae","uhkp","XKOZ","A8SE","RHMN","W%$&","#@MW"}
	local tonos={
		Color3.fromRGB(85,6,12),Color3.fromRGB(155,12,24),Color3.fromRGB(230,30,44),Color3.fromRGB(255,85,75),
		Color3.fromRGB(80,76,73),Color3.fromRGB(140,133,128),Color3.fromRGB(200,192,186),Color3.fromRGB(255,248,240),
	}
	local function capasPara(padre)
		local capas={}
		for k,color in ipairs(tonos) do
			capas[k]=crear("TextLabel",padre,{
				Size=UDim2.fromOffset(cols*cw+4,rows*TS),BackgroundTransparency=1,BorderSizePixel=0,
				Font=Enum.Font.Code,TextSize=TS,TextColor3=color,TextTransparency=0,
				TextXAlignment=Enum.TextXAlignment.Left,TextYAlignment=Enum.TextYAlignment.Top,
				Text="",Active=false,
			})
		end
		return capas
	end
	local function dibujar(capas,gx,gy,parpadeo,pupila,t)
		local yaw,pitch=.308*gx,.195*gy
		local cyaw,syaw,cp,sp=cos(yaw),sin(yaw),cos(pitch),sin(pitch)
		local hx,hy=.70*syaw-.124,.70*sp-.135
		local invert=1/(.565-pupila)
		local temblor=.025*sin(t*3.7)
		local fase=floor(t*5)
		local lineas={}
		for k=1,8 do lineas[k]={} end
		for j=1,rows do
			local y=(j-.5-rows/2)*dy
			local fila={}
			for k=1,8 do fila[k]=table.create(cols," ") end
			for i=1,cols do
				local x=X[i]
				local a,hueco=abs(x),abajoBase[i]-arribaBase[i]
				local sigue=gy*.072*hueco
				local arriba=arribaBase[i]+sigue+hueco*.78*parpadeo
				local abajo=abajoBase[i]+sigue*.54-hueco*.22*parpadeo
				local dt,db=y-arriba,abajo-y
				local n=(j-1)*cols+i
				local s,m=sal[n],mota[n]
				local luz,blanco=0,false
				if dt<=0 or db<=0 or a>=1 or parpadeo>.995 then
					local esArriba=dt<db
					local d=max(0,esArriba and -dt or -db)
					local estira=esArriba and 1+1.31*parpadeo or 1+.32*parpadeo
					local h=floor(d/dy/estira+.5)
					if h<filasPiel then
						local dato=(esArriba and pielArriba or pielAbajo)[i][h]
						luz,blanco=lim(dato[1]),dato[2]
						luz*=(1-.29*parpadeo)*(1-suave(.635,.816,abs(y)))
					end
				else
					local z=sqrt(max(0,1.4161-x*x-y*y))
					local rz=x*syaw+cyaw*z
					local u,v=x*cyaw-syaw*z,y*cp-sp*rz
					local r=sqrt(u*u+v*v)
					local sombraParpado=(.19+.81*suave(0,.143,dt))*(.42+.58*suave(0,.094,db))
					if r<pupila then
						luz=.014
					elseif r<.565 then
						local radio=min(RAD-1,floor((r-pupila)*invert*RAD))
						local ang=floor((math.atan2(v,u)/(2*PI)+.5)*ANG)%ANG
						local c=radio*ANG+ang
						blanco=irisBlanco[c]
						luz=irisLuz[c]*(.98+.1*m+.16*y)*sombraParpado
					else
						local ix,iy=floor(u*128+S/2),floor(v*128+H/2)
						local sangre=(ix>=0 and ix<S and iy>=0 and iy<H) and venas[iy*S+ix] or 0
						local limbo=suave(.567,.615,r)
						local costado=1-suave(.51,1.01,a)
						local rojez=.66*sangre+.08*m+.04*(s-.5)+.275*(1-costado)
						blanco=rojez<.295
						luz=(.692+.145*m+.08*(s-.5)+.08*y-.31*sangre)*(.12+.88*costado)*sombraParpado*limbo
						if not blanco then luz*=.72 end
					end
					local du,dv=x-hx,y-hy
					local g1=(du+.14*dv)^2*720+dv*dv*650
					local g2=(du-.049)^2*5000+(dv+.014)^2*5100
					local g3=(x-.104-.68*syaw)^2*2230+(y-.043-.66*sp)^2*2100
					local destello=(1.55*exp(-g1)+.23*exp(-.18*g1)+1.14*exp(-g2)+1.1*exp(-g3))*sombraParpado
					if destello>.072 then luz=max(luz,min(1,destello)+.31*luz);blanco=true end
				end
				if luz>=.058 then
					local titila=((fase+23)*s*3.98)%1
					luz=lim(luz*(.98+temblor+.075*(titila-.5))+.057*(s-.5))
					local densidad=min(#familias-1,floor(luz*14.35+s*3.15-.76))
					if densidad>=0 then
						local variante=(floor(s*313)+(titila<.1 and 1 or 0))%4+1
						local nivel=math.clamp(math.ceil(luz^.74*4),1,4)+(blanco and 4 or 0)
						fila[nivel][i]=string.sub(familias[densidad+1],variante,variante)
					end
				end
			end
			for k=1,8 do lineas[k][j]=table.concat(fila[k]) end
		end
		for k=1,8 do capas[k].Text=table.concat(lineas[k],"\n") end
	end
	return capasPara,dibujar
end
-- El icono vive en una ScreenGui independiente: ocultar el panel no lo oculta.
-- No hay UIStroke, fondo opaco, marco, borde, vidrio ni X junto al ojo.
local guiOjo=crear("ScreenGui",playerGui,{
	Name="CarlosOjoFlotante",ResetOnSpawn=false,DisplayOrder=30,
	IgnoreGuiInset=true,ZIndexBehavior=Enum.ZIndexBehavior.Sibling,Enabled=false,
})
mini=crear("Frame",guiOjo,{
	Name="OjoFlotante",Position=UDim2.new(1,-188,0,76),
	Size=UDim2.fromOffset(176,128),BackgroundTransparency=1,BorderSizePixel=0,
	Active=true,ClipsDescendants=true,
})
local lienzo=crear("Frame",mini,{
	Size=UDim2.fromOffset(400,290),BackgroundTransparency=1,BorderSizePixel=0,
})
crear("UIScale",lienzo,{Scale=.44})
local abrirPanel=crear("TextButton",mini,{
	Name="AbrirPanel",Size=UDim2.fromScale(1,1),BackgroundTransparency=1,
	BorderSizePixel=0,Text="",AutoButtonColor=false,Active=true,ZIndex=20,
})
local capasPara,dibujar=crearRenderizadorOjo()
local capasPanel,capasMini=capasPara(fondoOjo),capasPara(lienzo)
dibujarOjo=function(...) dibujar(capasPanel,...) end
dibujarOjoMini=function(...) dibujar(capasMini,...) end
-- Los controles traslúcidos dejan ver el ojo del fondo.
for _,o in ipairs(interfaz:GetDescendants()) do
	if (o:IsA("TextButton") or o:IsA("TextLabel") or o:IsA("ScrollingFrame")) and o.BackgroundTransparency==0 then
		o.BackgroundTransparency=.5
		if not o:IsA("ScrollingFrame") then o.TextStrokeTransparency=.3 end
	end
end
-- ===== CORRECCIÓN CENTRAL DE MINIMIZAR / RESTAURAR =====
-- Una única función actualiza ambas ScreenGui. No depende de un cambio tardío
-- de propiedad y el icono se prepara antes de enlazar Insert.
local minimizado=false
local actualizando=false
local function setMinimizado(valor)
	if eliminado then return end
	actualizando=true
	minimizado=valor==true
	gui.Enabled=not minimizado
	guiOjo.Enabled=minimizado
	mini.Visible=minimizado
	actualizando=false
	-- Dibujar inmediatamente para no enseñar un icono vacío al ocultarlo.
	if minimizado then dibujarOjoMini(0,0,0,.251,os.clock()) end
end
conectar(gui:GetPropertyChangedSignal("Enabled"),function()
	if not actualizando and not eliminado then setMinimizado(not gui.Enabled) end
end)
conectar(minimizar.Activated,function() setMinimizado(true) end)
-- Insert en prioridad alta, Begin solamente; funciona incluso si otra GUI
-- consume la entrada. No se duplica en InputBegan.
CAS:BindActionAtPriority(ACTION,function(_,estado)
	if estado==Enum.UserInputState.Begin then setMinimizado(not minimizado) end
	return Enum.ContextActionResult.Sink
end,false,Enum.ContextActionPriority.High.Value+1,Enum.KeyCode.Insert)
-- Arrastre unificado: clic breve restaura, arrastre mueve sin restaurar.
-- El área táctil es invisible y cubre solamente el ojo.
local arrastres={}
local function activarArrastre(zona,objetivo,alClic,escalaPos)
	conectar(zona.InputBegan,function(input)
		local tipo=input.UserInputType
		if tipo~=Enum.UserInputType.MouseButton1 and tipo~=Enum.UserInputType.Touch then return end
		if arrastrando then return end
		arrastres[zona]={input=input,inicio=input.Position,pos=objetivo.AbsolutePosition,movido=false,objetivo=objetivo,alClic=alClic,escalaPos=escalaPos}
	end)
end
activarArrastre(abrirPanel,mini,function() setMinimizado(false) end)
activarArrastre(titulo,marco,nil)
activarArrastre(radar,radar,nil)
local function moverObjeto(a,delta)
	local objetivo=a.objetivo
	local padre=objetivo.Parent
	local origen=Vector2.zero
	-- ScreenGuis no tienen una posición local; los marcos internos sí.
	if padre:IsA("GuiObject") then origen=padre.AbsolutePosition end
	local cam=workspace.CurrentCamera
	local pantalla=cam and cam.ViewportSize or Vector2.new(800,600)
	if padre:IsA("GuiObject") then pantalla=padre.AbsoluteSize
	elseif padre:IsA("ScreenGui") then pantalla=padre.AbsoluteSize end
	local s=objetivo.AbsoluteSize
	local x=math.clamp(a.pos.X-origen.X+delta.X,0,math.max(0,pantalla.X-s.X))
	local y=math.clamp(a.pos.Y-origen.Y+delta.Y,0,math.max(0,pantalla.Y-s.Y))
	objetivo.AnchorPoint=Vector2.zero
	objetivo.Position=UDim2.fromOffset(x,y)
end
conectar(UIS.InputChanged,function(input)
	if arrastrando and (input.UserInputType==Enum.UserInputType.MouseMovement or input.UserInputType==Enum.UserInputType.Touch) then arrastrando(input.Position.X) end
	for _,a in pairs(arrastres) do
		local raton=a.input.UserInputType==Enum.UserInputType.MouseButton1 and input.UserInputType==Enum.UserInputType.MouseMovement
		if raton or input==a.input then
			local d=input.Position-a.inicio
			if d.Magnitude>8 then a.movido=true end
			if a.movido then moverObjeto(a,d) end
		end
	end
end)
conectar(UIS.InputEnded,function(input)
	if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then arrastrando=nil end
	for zona,a in pairs(arrastres) do
		local raton=a.input.UserInputType==Enum.UserInputType.MouseButton1 and input.UserInputType==Enum.UserInputType.MouseButton1
		if raton or input==a.input then
			arrastres[zona]=nil
			if not a.movido and a.alClic then a.alClic() end
		end
	end
end)
-- Animación sincronizada del mismo ojo realista para ambos tamaños.
local miraX,miraY=0,0
local proximoParpadeo,inicioParpadeo=os.clock()+3,-10
local ultimoOjo,pupila,ratonAntes,ultimoMovimiento=0,.251,Vector2.zero,-10
local siguienteMirada,libreX,libreY=0,0,0
local function paso(a,b,v)
	local t=math.clamp((v-a)/(b-a),0,1)
	return t*t*(3-2*t)
end
conectar(RunService.RenderStepped,function()
	local ahora=os.clock()
	if ahora-ultimoOjo<.08 then return end
	ultimoOjo=ahora
	local raton=UIS:GetMouseLocation()
	-- El icono ignora el inset; el panel no. Convertir las coordenadas en
	-- cada caso mantiene la pupila mirando al cursor correcto.
	if not minimizado then raton-=GuiService:GetGuiInset() end
	local mirado=minimizado and mini or fondoOjo
	local centro=mirado.AbsolutePosition+mirado.AbsoluteSize/2
	local delta=(raton-centro)/(minimizado and 132 or 300)
	if (raton-ratonAntes).Magnitude>2 then ratonAntes,ultimoMovimiento=raton,ahora end
	if ahora-ultimoMovimiento>3.75 then
		if ahora>=siguienteMirada then
			libreX,libreY=(math.random()-.5)*1.47,(math.random()-.5)*1.07
			siguienteMirada=ahora+1.05+math.random()*2.55
		end
		delta=Vector2.new(libreX,libreY)
	end
	miraX+=(math.clamp(delta.X,-1,1)-miraX)*.35
	miraY+=(math.clamp(delta.Y,-1,1)-miraY)*.35
	if ahora>=proximoParpadeo then inicioParpadeo=ahora;proximoParpadeo=ahora+3+math.random()*3 end
	local edad=ahora-inicioParpadeo
	local parpadeo=paso(0,.106,edad)*(1-paso(.133,.327,edad))
	pupila+=(.248+.012*math.sin(1.6*ahora)+.027*parpadeo-pupila)*.4
	if minimizado then dibujarOjoMini(miraX,miraY,parpadeo,pupila,ahora)
	else dibujarOjo(miraX,miraY,parpadeo,pupila,ahora) end
end)
-- Eliminar toda la interfaz, efectos y conexiones, incluyendo el icono.
local function borrarTodo()
	if eliminado then return end
	eliminado=true
	CAS:UnbindAction(ACTION)
	RunService:UnbindFromRenderStep(RENDER_AIM)
	RunService:UnbindFromRenderStep(RENDER_ESP)
	for _,c in ipairs(conexiones) do c:Disconnect() end
	for _,m in pairs(marcas) do m:Destroy() end
	for _,c in pairs(chams) do c:Destroy() end
	quitarAura()
	gui:Destroy();capa:Destroy();marcaAgua:Destroy();guiOjo:Destroy()
	script:Destroy()
end
local confirmando=false
conectar(cerrar.Activated,function()
	if confirmando then borrarTodo();return end
	confirmando=true;cerrar.Text="¿Sí?"
	task.delay(2,function() confirmando=false;if not eliminado and cerrar.Parent then cerrar.Text="X" end end)
end)
conectar(UIS.InputBegan,function(input,procesado)
	if input.KeyCode==Enum.KeyCode.Delete then
		borrarTodo();return
	end
	if procesado then return end
	if teclas[input.KeyCode] then teclas[input.KeyCode]() end
end)
-- Inicialización al final: todos los controles ya existen.
abrir("Aim")
pintar()
setMinimizado(false)
dibujarOjo(0,0,0,.251,os.clock())
