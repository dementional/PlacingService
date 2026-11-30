local UserInputS = game:GetService("UserInputService")
local RepS = game:GetService("ReplicatedStorage")

local modules = script:FindFirstAncestor("Modules")
local shared = RepS.Shared

local libraries = RepS.Libraries
local internal = script.Internal

local Utility = require(shared.Utility)
local Settings = require(shared.Settings)

local Trove = require(libraries.Trove)
local LemonSignal = require(libraries.LemonSignal)
local ParamsBuilder = require(libraries.ParamsBuilder)

local Validation = require(shared.Modules.Validation)

local Snapping = require(internal.Snapping)
local Preview = require(internal.Preview)

local camera: Camera = workspace.CurrentCamera

const GRID_UNIT: number = Settings.GridUnit
const ROTATION_UNIT: number = Settings.RotationUnit

const AREA_TAG: string = Settings.AreaTag
const AREA_HEIGHT: number = Settings.AreaHeight

const LERP_SPEED: number = Settings.LerpSpeed
const EPSILON: number = 1e-4

local currentTrove: Trove = Trove.new()

local placementStartedEvent: Signal<> = LemonSignal.new()
local placementEndedEvent: Signal<> = LemonSignal.new()

local renderedEvent: Signal<Instance, CFrame, boolean> = LemonSignal.new()

type Trove = Trove.Trove
type Signal<T...> = LemonSignal.Signal<T...>
type Params = ParamsBuilder.Params

local PlacingService = {
	CFrame = nil,

	CanPlace = false,
	CanRender = true,

	GridUnit = nil,
	RaycastParams = nil,

	PlacementStarted = placementStartedEvent,
	PlacementEnded = placementEndedEvent,

	Rendered = renderedEvent
}

function PlacingService.GetPreview(): Instance?
	local preview: Instance? = PlacingService._Preview
	return preview
end

function PlacingService.GetLimits(rangeX: NumberRange, rangeZ: NumberRange): (NumberRange, NumberRange)
	local cornersInPivot: { Vector3 } = PlacingService._CornersInPivot or {}
	local rotationCF: CFrame = PlacingService._RotationCFrame or CFrame.identity

	local minCornerX: number, maxCornerX: number = 0, 0
	local minCornerZ: number, maxCornerZ: number = 0, 0

	for _, cornerInPivot: Vector3 in cornersInPivot do
		local rotatedCorner: Vector3 = rotationCF:VectorToWorldSpace(cornerInPivot)
		local cornerX: number = rotatedCorner.X
		local cornerZ: number = rotatedCorner.Z

		minCornerX = math.min(minCornerX, cornerX)
		maxCornerX = math.max(maxCornerX, cornerX)
		minCornerZ = math.min(minCornerZ, cornerZ)
		maxCornerZ = math.max(maxCornerZ, cornerZ)
	end

	local lowX: number = rangeX.Min - minCornerX
	local highX: number = rangeX.Max - maxCornerX
	local lowZ: number = rangeZ.Min - minCornerZ
	local highZ: number = rangeZ.Max - maxCornerZ

	local middleX: number = (lowX + highX) / 2
	local middleZ: number = (lowZ + highZ) / 2

	local limitX: NumberRange = if lowX <= highX then NumberRange.new(lowX, highX) else NumberRange.new(middleX)
	local limitZ: NumberRange = if lowZ <= highZ then NumberRange.new(lowZ, highZ) else NumberRange.new(middleZ)

	return limitX, limitZ
end

function PlacingService.GetAreaLimits(area: BasePart): (NumberRange, NumberRange)
	local areaSize: Vector3 = area.Size

	local halfX: number = areaSize.X / 2
	local halfZ: number = areaSize.Z / 2

	local rangeX: NumberRange = NumberRange.new(-halfX, halfX)
	local rangeZ: NumberRange = NumberRange.new(-halfZ, halfZ)
	local limitX: NumberRange, limitZ: NumberRange = PlacingService.GetLimits(rangeX, rangeZ)

	return limitX, limitZ
end

function PlacingService.GetHit(): (RaycastResult?, Vector3?)
	local raycastParams: RaycastParams? = PlacingService.RaycastParams
	if not raycastParams then return nil end

	local raycastResult: RaycastResult? = Utility.General.GetMouseResult(raycastParams)
	local hitPos: Vector3? = if raycastResult then raycastResult.Position else nil
	local hitArea: BasePart? = if hitPos then Validation.GetArea(hitPos) else nil

	if
		raycastResult
		and hitPos
		and hitArea
	then
		PlacingService._Area = hitArea
		return raycastResult, hitPos
	end

	local areas: { BasePart } = Validation.GetAreas()
	local area: BasePart? = PlacingService._Area or areas[1]

	if not area then return nil end

	local areaCF: CFrame = area.CFrame
	local areaSize: Vector3 = area.Size

	local topCF: CFrame = areaCF * CFrame.new(0, areaSize.Y / 2, 0)
	local topPos: Vector3 = topCF.Position
	local upVector: Vector3 = topCF.UpVector

	local mousePos: Vector2 = UserInputS:GetMouseLocation()
	local ray: Ray = camera:ViewportPointToRay(mousePos.X, mousePos.Y)

	local rayOrigin: Vector3 = ray.Origin
	local rayDirection: Vector3 = ray.Direction
	local facing: number = rayDirection:Dot(upVector)

	if facing > -EPSILON then return nil end

	local distance: number = (topPos - rayOrigin):Dot(upVector) / facing
	local planePos: Vector3 = rayOrigin + rayDirection * distance

	local localPos: Vector3 = topCF:PointToObjectSpace(planePos)
	local localX: number = localPos.X
	local localZ: number = localPos.Z

	local limitX: NumberRange, limitZ: NumberRange = PlacingService.GetAreaLimits(area)

	local clampedX: number = math.clamp(localX, limitX.Min, limitX.Max)
	local clampedZ: number = math.clamp(localZ, limitZ.Min, limitZ.Max)

	local clampedLocalPos: Vector3 = Vector3.new(clampedX, AREA_HEIGHT, clampedZ)
	local downOrigin: Vector3 = topCF:PointToWorldSpace(clampedLocalPos)
	local downDirection: Vector3 = upVector * -AREA_HEIGHT * 2
	local downRaycastResult: RaycastResult? = workspace:Raycast(downOrigin, downDirection, raycastParams)

	if not downRaycastResult then return nil end

	local targetPos: Vector3 = downRaycastResult.Position
	return downRaycastResult, targetPos
end

function PlacingService.GetTargetCFrame(): CFrame?
	local preview: Instance? = PlacingService.GetPreview()
	if not preview then return nil end

	local raycastResult: RaycastResult?, targetPos: Vector3? = PlacingService.GetHit()

	if not (
		raycastResult
		and targetPos
		)
	then
		return nil end

	local hitInstance: Instance = raycastResult.Instance
	local hitPos: Vector3 = raycastResult.Position
	local normal: Vector3 = raycastResult.Normal

	if not (hitInstance:IsA("BasePart")) then return nil end

	local gridUnitOverride: number? = PlacingService.GridUnit
	local gridUnit: number = gridUnitOverride or GRID_UNIT

	local size: Vector3 = PlacingService._Size
	local rotationCF: CFrame = PlacingService._RotationCFrame

	local gridCF: CFrame = hitInstance.CFrame
	local surfaceCF: CFrame = Snapping.GetSurfaceCFrame(gridCF, normal)

	local upVector: Vector3 = surfaceCF.UpVector
	local rightVector: Vector3 = surfaceCF.RightVector
	local lookVector: Vector3 = surfaceCF.ZVector

	local snapRightVector: Vector3, snapLookVector: Vector3, sizeX: number, sizeZ: number =
		Snapping.GetSnapAxes(surfaceCF, rotationCF, size)

	local hitUpVector: Vector3 = gridCF.UpVector
	local facingUp: number = normal:Dot(hitUpVector)
	local isOnArea: boolean =
		hitInstance:HasTag(AREA_TAG)
		and facingUp > 1 - EPSILON

	local gridPos: Vector3 = gridCF.Position
	local faceRangeU: NumberRange?
	local faceRangeV: NumberRange?

	if not isOnArea then
		gridPos, faceRangeU, faceRangeV = Snapping.GetFaceRanges(hitInstance, hitPos, gridPos, surfaceCF)
	end

	local relativePos: Vector3 = targetPos - gridPos

	local height: number = relativePos:Dot(upVector)
	local tangentU: number = relativePos:Dot(rightVector)
	local tangentV: number = relativePos:Dot(lookVector)

	local snapU: number = relativePos:Dot(snapRightVector)
	local snapV: number = relativePos:Dot(snapLookVector)

	local snappedU: number = Snapping.SnapToGrid(snapU, gridUnit, sizeX)
	local snappedV: number = Snapping.SnapToGrid(snapV, gridUnit, sizeZ)
	local snappedOffset: Vector3 = snapRightVector * snappedU + snapLookVector * snappedV

	local snappedTangentU: number = snappedOffset:Dot(rightVector)
	local snappedTangentV: number = snappedOffset:Dot(lookVector)

	if isOnArea then
		local limitX: NumberRange, limitZ: NumberRange = PlacingService.GetAreaLimits(hitInstance)

		local clampedTangentU: number = math.clamp(snappedTangentU, limitX.Min, limitX.Max)
		local clampedTangentV: number = math.clamp(snappedTangentV, limitZ.Min, limitZ.Max)

		snappedTangentU = Snapping.SnapToEdges(tangentU, clampedTangentU, limitX)
		snappedTangentV = Snapping.SnapToEdges(tangentV, clampedTangentV, limitZ)
	elseif
		faceRangeU
		and faceRangeV
	then
		local limitU: NumberRange, limitV: NumberRange = PlacingService.GetLimits(faceRangeU, faceRangeV)

		snappedTangentU = Snapping.SnapToTravel(tangentU, limitU, gridUnit)
		snappedTangentV = Snapping.SnapToTravel(tangentV, limitV, gridUnit)
	end

	local snappedPos: Vector3 = gridPos + (upVector * height) + (rightVector * snappedTangentU) + (lookVector * snappedTangentV)
	local finalCF: CFrame = PlacingService.GetFinalCFrame(surfaceCF, snappedPos, upVector)

	return finalCF
end

function PlacingService.GetFinalCFrame(
	surfaceCF: CFrame,
	snappedPos: Vector3,
	upVector: Vector3
): CFrame
	local rotationCF: CFrame = PlacingService._RotationCFrame
	local cornersInPivot: { Vector3 }? = PlacingService._CornersInPivot
	local finalCF: CFrame = Snapping.GetFinalCFrame(surfaceCF, rotationCF, cornersInPivot, snappedPos, upVector)

	return finalCF
end

function PlacingService.SetPreview(instance: Instance)
	PlacingService.Cancel()

	local raycastParams: RaycastParams = RaycastParams.new()
	local params: Params = ParamsBuilder.new(raycastParams)
	local areas: { BasePart } = Validation.GetAreas()

	params:Include(workspace.Objects)
	params:Include(workspace.Other)

	for _, area: BasePart in areas do
		params:Include(area)
	end

	PlacingService.RaycastParams = raycastParams
	PlacingService._Params = params

	PlacingService.UpdatePreview(instance)
	currentTrove:BindToRenderStep("Render", Enum.RenderPriority.Camera.Value, PlacingService.Render)

	placementStartedEvent:Fire()
end

function PlacingService.UpdatePreview(instance: Instance)
	local newPreview: Instance = instance:Clone()
	local pivot: CFrame = newPreview:GetPivot()
	local size: Vector3, cornersInPivot: { Vector3 } = Utility.Model.GetLocalBoundingBox(newPreview, pivot)

	local tempFolder: Folder = workspace.Temp
	local params: Params = PlacingService._Params

	PlacingService._Preview = newPreview
	PlacingService._CornersInPivot = cornersInPivot
	PlacingService._Size = size
	PlacingService._RotationCFrame = PlacingService._RotationCFrame or CFrame.identity
	PlacingService._VisualCFrame = nil

	Preview.Modify(newPreview)

	newPreview.Parent = tempFolder
	params:Exclude(newPreview)

	currentTrove:Add(newPreview)

	local targetCF: CFrame? = PlacingService.GetTargetCFrame()
	if not targetCF then return end

	newPreview:PivotTo(targetCF)
	PlacingService.CFrame = targetCF
end

function PlacingService.Render(deltaTime: number)
	local canRender: boolean = PlacingService.CanRender
	if not canRender then return end

	local preview: Instance? = PlacingService.GetPreview()
	if not preview then return end

	local targetCF: CFrame? = PlacingService.GetTargetCFrame() or PlacingService.CFrame
	if not targetCF then return end

	preview:PivotTo(targetCF)

	local hasValidPlacement: boolean = Validation.HasValidPlacement(preview)

	PlacingService.CanPlace = hasValidPlacement
	PlacingService.CFrame = targetCF

	local alpha: number = 1 - math.exp(-LERP_SPEED * deltaTime)
	local visualCF: CFrame? = PlacingService._VisualCFrame
	local newVisualCF: CFrame = if visualCF then visualCF:Lerp(targetCF, alpha) else targetCF

	local visualPos: Vector3 = newVisualCF.Position
	local finalVisualCF: CFrame = CFrame.new(visualPos) * targetCF.Rotation

	PlacingService._VisualCFrame = newVisualCF

	preview:PivotTo(finalVisualCF)
	renderedEvent:Fire(preview, targetCF, hasValidPlacement)
end

function PlacingService.Rotate(axis: Vector3)
	local rotationCF: CFrame = PlacingService._RotationCFrame or CFrame.identity
	local rotationAngle: number = math.rad(ROTATION_UNIT)
	local rotation: CFrame = CFrame.fromAxisAngle(axis, rotationAngle)

	PlacingService._RotationCFrame = rotationCF * rotation
end

function PlacingService.Cancel()
	local preview: Instance? = PlacingService.GetPreview()
	local wasPlacing: boolean = preview ~= nil

	currentTrove:Clean()

	PlacingService.CFrame = nil

	PlacingService.CanPlace = false

	PlacingService.GridUnit = nil
	PlacingService.RaycastParams = nil

	PlacingService._Preview = nil
	PlacingService._Params = nil
	PlacingService._Area = nil
	PlacingService._RotationCFrame = nil
	PlacingService._CornersInPivot = nil
	PlacingService._Size = nil
	PlacingService._VisualCFrame = nil

	if wasPlacing then placementEndedEvent:Fire() end
end

PlacingService.GetTargetCF = PlacingService.GetTargetCFrame

return PlacingService
