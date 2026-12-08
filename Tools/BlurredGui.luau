-- Edited version of @ImSnox's Blur Controller by @CaptainSkira
-- The script was weirdly done, it was a module script slightly changed so it could work as a LocalScript
-- I changed it back to a ModuleScript, removed any script.Parent mention and fixed the part size to fit frames correctly

-- added some optimization there and there

local RS = game:GetService("RunService")
local Lighting          = game:GetService("Lighting")
local camera            = workspace.CurrentCamera

local BLUR_SIZE, PART_SIZE, PART_TRANSPARENCY, BLUR_OBJ, EXTRA, NO_TRANSPARENT

local BlursList         = {}
local BlurredGui        = {}

local init = false

BlurredGui.__index      = BlurredGui

function rayPlaneIntersect(planePos, planeNormal, rayOrigin, rayDirection)
	local n = planeNormal
	local d = rayDirection
	local v = rayOrigin - planePos

	local num = n.x*v.x + n.y*v.y + n.z*v.z
	local den = n.x*d.x + n.y*d.y + n.z*d.z
	local a = -num / den

	return rayOrigin + a * rayDirection, a
end

function BlurredGui.Remove(frame:Frame)
	local found = false
	for i = #BlursList, 1, -1 do
		local blurObj = BlursList[i]
		if blurObj.Frame == frame then
			blurObj.Part:Destroy()
			table.remove(BlursList,i)
			found = true -- handles frames who were applied multiple blur
		end
	end
	return found
end

function BlurredGui.New(frame:Frame, shape:string?)
	if not init then
		--warn("init() has not been called yet.")
		BlurredGui.Init()
	end

	local blurPart        = Instance.new("Part")
	blurPart.Size         = Vector3.new(1, 1, 1) * 0.01 -- was 0.01 but it didn't fill frames perfectly
	blurPart.Anchored     = true
	blurPart.CanCollide   = false
	blurPart.CanTouch     = false
	blurPart.Material     = Enum.Material.Glass
	blurPart.Transparency = PART_TRANSPARENCY
	blurPart.Parent       = camera
	blurPart.Name         = frame.Name

	local mesh
	shape = shape or "Rectangle"
	if (shape == "Rectangle") then
		mesh        = Instance.new("BlockMesh")
		mesh.Parent = blurPart
	elseif (shape == "Oval") then
		mesh          = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent   = blurPart
	end

	local ignoreInset = false
	local currentObj  = frame

	while true do
		currentObj = currentObj.Parent

		if (currentObj and currentObj:IsA("ScreenGui")) then
			ignoreInset = currentObj.IgnoreGuiInset
			break
		elseif (currentObj == nil) then
			break
		end
	end

	local new = setmetatable({
		Frame          = frame;
		Part           = blurPart;
		Mesh           = mesh;
		IgnoreGuiInset = ignoreInset;
	}, BlurredGui)

	BlursList[#BlursList + 1] = new

	return new
end

function updateGui(blurObj)
	local curr = blurObj.Frame
	if NO_TRANSPARENT and curr.BackgroundTransparency == 1 then
		blurObj.Part.Transparency = 1
		return
	else
		while curr do
			if curr:IsA("GuiObject") and not curr.Visible then
				blurObj.Part.Transparency = 1
				return
			end
			curr = curr.Parent
		end
	end

	local frame  = blurObj.Frame
	local part   = blurObj.Part
	local mesh   = blurObj.Mesh

	part.Transparency = PART_TRANSPARENCY

	local corner0 = frame.AbsolutePosition + BLUR_SIZE
	local corner1 = corner0 + frame.AbsoluteSize - BLUR_SIZE*2
	local ray0, ray1

	if (blurObj.IgnoreGuiInset) then
		ray0 = camera:ViewportPointToRay(corner0.X, corner0.Y, 1)
		ray1 = camera:ViewportPointToRay(corner1.X, corner1.Y, 1)
	else
		ray0 = camera:ScreenPointToRay(corner0.X, corner0.Y, 1)
		ray1 = camera:ScreenPointToRay(corner1.X, corner1.Y, 1)
	end

	local planeOrigin = camera.CFrame.Position + camera.CFrame.LookVector * (0.05 - camera.NearPlaneZ)
	local planeNormal = camera.CFrame.LookVector
	local pos0 = rayPlaneIntersect(planeOrigin, planeNormal, ray0.Origin, ray0.Direction)
	local pos1 = rayPlaneIntersect(planeOrigin, planeNormal, ray1.Origin, ray1.Direction)

	pos0 = camera.CFrame:PointToObjectSpace(pos0)
	pos1 = camera.CFrame:PointToObjectSpace(pos1)

	local size   = pos1 - pos0
	local center = (pos0 + pos1)/2

	mesh.Offset = center + EXTRA
	mesh.Scale  = (size / PART_SIZE) --+ Vector3.new(0.7,-.7,0)
end

function BlurredGui.UpdateAll()
	camera = workspace.CurrentCamera
	for i = #BlursList, 1, -1 do
		local blurObj = BlursList[i]
		if not blurObj.Frame.Parent then
			blurObj.Part:Destroy()
			table.remove(BlursList,i)
		else
			updateGui(blurObj)
			blurObj.Part.CFrame = camera.CFrame
		end
	end
	for _,v in ipairs(Lighting:GetChildren()) do
		if v:IsA("DepthOfFieldEffect") and v ~= BLUR_OBJ then v.Enabled = false end
	end
	BLUR_OBJ.FocusDistance = 0.25 - camera.NearPlaneZ
end

function BlurredGui.Init(data)
	if init then return end
	data = data or {}
	NO_TRANSPARENT = data.NO_TRANSPARENT or false
	EXTRA = data.Extra or Vector3.new(0,0,0)
	BLUR_SIZE = data.BlurSize or Vector2.new(10, 10)
	PART_SIZE = data.PartSize or 0.01
	PART_TRANSPARENCY = data.PartTransparency or 1 - 1e-7
	BLUR_OBJ = Instance.new("DepthOfFieldEffect",Lighting)
	BLUR_OBJ.FarIntensity = data.FarIntensity or 0
	BLUR_OBJ.NearIntensity = data.NearIntensity or 0.25
	BLUR_OBJ.FocusDistance = data.FocusDistance or 0.25
	BLUR_OBJ.InFocusRadius = data.InFocusRadius or 0
	for _,v in ipairs(Lighting:GetChildren()) do
		if v:IsA("DepthOfFieldEffect") and v ~= BLUR_OBJ then v.Enabled = false end
	end
	init = true
	return BlurredGui
end

RS:BindToRenderStep("BlurredGuiUpdate",Enum.RenderPriority.Camera.Value + 1,BlurredGui.UpdateAll)

return BlurredGui
