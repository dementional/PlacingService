const EPSILON: number = 1e-4
const FACE_EPSILON: number = 1e-2

return {
	GetSurfaceCFrame = function(gridCF: CFrame, normal: Vector3): CFrame
		local upVector: Vector3 = normal
		local upOffset: number = (upVector - Vector3.yAxis).Magnitude
		local isUp: boolean = upOffset < EPSILON

		if isUp then upVector = Vector3.yAxis end

		local rightVector: Vector3 = gridCF.RightVector
		local rightFacing: number = upVector:Dot(rightVector)
		local rightFacingSize: number = math.abs(rightFacing)

		if rightFacingSize > 0.999 then rightVector = gridCF.LookVector end

		rightVector = (rightVector - upVector * rightVector:Dot(upVector)).Unit
		local lookVector: Vector3 = rightVector:Cross(upVector).Unit
		local surfaceCF: CFrame = CFrame.fromMatrix(Vector3.zero, rightVector, upVector, lookVector)

		return surfaceCF
	end,

	GetFinalCFrame = function(
		surfaceCF: CFrame,
		rotationCF: CFrame,
		cornersInPivot: { Vector3 }?,
		snappedPos: Vector3,
		upVector: Vector3
	): CFrame
		local finalRotation: CFrame = surfaceCF * rotationCF
		local minHeight: number = math.huge

		if cornersInPivot then
			for _, cornerInPivot: Vector3 in cornersInPivot do
				local worldVector: Vector3 = finalRotation:VectorToWorldSpace(cornerInPivot)
				local heightOnNormal: number = worldVector:Dot(upVector)

				if heightOnNormal < minHeight then minHeight = heightOnNormal end
			end
		else minHeight = 0 end

		local finalPos: Vector3 = snappedPos + (upVector * -minHeight)
		local finalCF: CFrame = CFrame.new(finalPos) * finalRotation

		return finalCF
	end,

	GetFaceRanges = function(
		hitInstance: BasePart,
		hitPos: Vector3,
		gridPos: Vector3,
		surfaceCF: CFrame
	): (Vector3, NumberRange?, NumberRange?)
		local upVector: Vector3 = surfaceCF.UpVector
		local rightVector: Vector3 = surfaceCF.RightVector
		local lookVector: Vector3 = surfaceCF.ZVector

		local hitCF: CFrame = hitInstance.CFrame
		local halfHitSize: Vector3 = hitInstance.Size / 2

		local minFaceU: number, maxFaceU: number = math.huge, -math.huge
		local minFaceV: number, maxFaceV: number = math.huge, -math.huge

		for signX: number = -1, 1, 2 do
			for signY: number = -1, 1, 2 do
				for signZ: number = -1, 1, 2 do
					local cornerSign: Vector3 = Vector3.new(signX, signY, signZ)
					local corner: Vector3 = hitCF:PointToWorldSpace(halfHitSize * cornerSign)

					local planeDistance: number = math.abs((corner - hitPos):Dot(upVector))
					local isOnFace: boolean = planeDistance < FACE_EPSILON

					if not (isOnFace) then continue end

					local cornerOffset: Vector3 = corner - gridPos
					local cornerU: number = cornerOffset:Dot(rightVector)
					local cornerV: number = cornerOffset:Dot(lookVector)

					minFaceU = math.min(minFaceU, cornerU)
					maxFaceU = math.max(maxFaceU, cornerU)
					minFaceV = math.min(minFaceV, cornerV)
					maxFaceV = math.max(maxFaceV, cornerV)
				end
			end
		end

		local hasFace: boolean = minFaceU < math.huge
		if not (hasFace) then return gridPos, nil, nil end

		local faceGridPos: Vector3 = gridPos + rightVector * minFaceU + lookVector * minFaceV
		local faceRangeU: NumberRange = NumberRange.new(0, maxFaceU - minFaceU)
		local faceRangeV: NumberRange = NumberRange.new(0, maxFaceV - minFaceV)

		return faceGridPos, faceRangeU, faceRangeV
	end,

	GetSnapAxes = function(
		surfaceCF: CFrame,
		rotationCF: CFrame,
		size: Vector3
	): (Vector3, Vector3, number, number)
		local objectRight: Vector3 = rotationCF.RightVector
		local objectUp: Vector3 = rotationCF.UpVector
		local objectLook: Vector3 = rotationCF.ZVector

		local flatRight: Vector3 = Vector3.new(objectRight.X, 0, objectRight.Z)
		local flatLook: Vector3 = Vector3.new(objectLook.X, 0, objectLook.Z)

		local flatRightSize: number = flatRight.Magnitude
		local flatLookSize: number = flatLook.Magnitude

		local yawRight: Vector3 = if flatRightSize >= flatLookSize then flatRight.Unit else flatLook.Unit
		local yawLook: Vector3 = yawRight:Cross(Vector3.yAxis)

		local sizeX: number, sizeY: number, sizeZ: number = size.X, size.Y, size.Z

		local extentX: number =
			math.abs(objectRight:Dot(yawRight)) * sizeX
			+ math.abs(objectUp:Dot(yawRight)) * sizeY
			+ math.abs(objectLook:Dot(yawRight)) * sizeZ

		local extentZ: number =
			math.abs(objectRight:Dot(yawLook)) * sizeX
			+ math.abs(objectUp:Dot(yawLook)) * sizeY
			+ math.abs(objectLook:Dot(yawLook)) * sizeZ

		local snapRightVector: Vector3 = surfaceCF:VectorToWorldSpace(yawRight)
		local snapLookVector: Vector3 = surfaceCF:VectorToWorldSpace(yawLook)

		return snapRightVector, snapLookVector, extentX, extentZ
	end,

	SnapToGrid = function(
		number: number,
		unit: number,
		axisSize: number
	): number
		local sizeInUnits: number = math.round(axisSize / unit)
		return
			if sizeInUnits % 2 ~= 0 then
				math.floor(number / unit) * unit + 0.5 * unit
			else math.floor(number / unit + 0.5) * unit
	end,

	SnapToEdges = function(
		number: number,
		snapped: number,
		limit: NumberRange
	): number
		local minLimit: number, maxLimit: number = limit.Min, limit.Max
		local nearest: number = snapped

		local nearestDistance: number = math.abs(number - nearest)
		local minDistance: number = math.abs(number - minLimit)
		local maxDistance: number = math.abs(number - maxLimit)

		if minDistance < nearestDistance then
			nearest = minLimit
			nearestDistance = minDistance
		end

		if maxDistance < nearestDistance then nearest = maxLimit end

		return nearest
	end,

	SnapToTravel = function(
		number: number,
		limit: NumberRange,
		unit: number
	): number
		local minLimit: number = limit.Min
		local travel: number = limit.Max - minLimit

		local stepCount: number = math.max(math.round(travel / unit), 1)
		local step: number = if travel > EPSILON then travel / stepCount else unit
		local snapped: number = minLimit + math.round((number - minLimit) / step) * step

		return snapped
	end
}
