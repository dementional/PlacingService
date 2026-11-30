return {
	Modify = function(instance: Instance)
		local instances: { Instance } = instance:GetDescendants()
		table.insert(instances, instance)

		for _, instance: Instance in instances do
			instance:AddTag("Preview")

			if instance:IsA("BasePart") then
				instance.CollisionGroup = "DoNotCollideWithPlayers"
				instance.Anchored = true
			elseif instance:IsA("ProximityPrompt") then instance.Enabled = false end
		end
	end
}
