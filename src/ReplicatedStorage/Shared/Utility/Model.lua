local Model = {}

function Model.GetParts(instance: Instance): { BasePart }
	local parts: { BasePart } = {}

	if instance:IsA("BasePart") then table.insert(parts, instance) end

	for _, descendant: Instance in instance:GetDescendants() do
		if not (descendant:IsA("BasePart")) then continue end

		table.insert(parts, descendant)
	end

	return parts
end

function Model.GetLocalBoundingBox(instance: Instance, customPivot: CFrame?): (Vector3, { Vector3 })
	local parts: { BasePart } = Model.GetParts(instance)
	local pivot: CFrame = customPivot or instance:GetPivot()

	local minX: number, minY: number, minZ: number = math.huge, math.huge, math.huge
	local maxX: number, maxY: number, maxZ: number = -math.huge, -math.huge, -math.huge

	local cornersInPivot: { Vector3 } = {}

	for _, part: BasePart in parts do
		local partCF: CFrame = part.CFrame
		local partSize: Vector3 = part.Size

		local sizeHalf: Vector3 = partSize / 2
		local isWedge: boolean = part:IsA("WedgePart")

		local localPartCF: CFrame = pivot:ToObjectSpace(partCF)

		for signX: number = -1, 1, 2 do
			for signY: number = -1, 1, 2 do
				for signZ: number = -1, 1, 2 do
					local isMissingCorner: boolean =
						isWedge
						and signY == 1
						and signZ == -1

					if not (not isMissingCorner) then continue end

					local cornerInPivot: Vector3 = localPartCF:PointToWorldSpace(
						Vector3.new(
							sizeHalf.X * signX,
							sizeHalf.Y * signY,
							sizeHalf.Z * signZ
						)
					)

					minX = math.min(minX, cornerInPivot.X)
					minY = math.min(minY, cornerInPivot.Y)
					minZ = math.min(minZ, cornerInPivot.Z)

					maxX = math.max(maxX, cornerInPivot.X)
					maxY = math.max(maxY, cornerInPivot.Y)
					maxZ = math.max(maxZ, cornerInPivot.Z)

					table.insert(cornersInPivot, cornerInPivot)
				end
			end
		end
	end

	local hasCorners: boolean = minX < math.huge
	local size: Vector3 = if hasCorners then Vector3.new(maxX - minX, maxY - minY, maxZ - minZ) else Vector3.zero

	return size, cornersInPivot
end

return Model
