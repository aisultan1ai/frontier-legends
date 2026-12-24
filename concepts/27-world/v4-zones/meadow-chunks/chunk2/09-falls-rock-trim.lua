-- Slice touch-up: take away the terrain rock that pokes out in front of the kit viewpoint rock beside the falls. Small box: x -300..-296, z -104..-96, y 4..36.
local CH=game:GetService("ChangeHistoryService") CH:SetWaypoint("H falls column: before")
local T=workspace.Terrain local r=Region3.new(Vector3.new(-300,4,-104),Vector3.new(-296,36,-96)) local m,o=T:ReadVoxels(r,4) local n=0
for i=1,#m do for j=1,#m[1] do for k=1,#m[1][1] do if m[i][j][k]~=Enum.Material.Air and m[i][j][k]~=Enum.Material.Water then n+=1 m[i][j][k]=Enum.Material.Air o[i][j][k]=0 end end end end
T:WriteVoxels(r,4,m,o) CH:SetWaypoint("H falls column: after") return "cells cleared "..n
