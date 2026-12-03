-- Death recap helpers. Pure Lua: the platform layer passes client values in.

local _, ns = ...

ns.Domain.Recap = {}

---Reads the recap ID from a death recap link (`|Hdeath:<id>|h`), the way the
---client's newest recap is found.
---@param link any Result of `C_DeathRecap.GetRecapLink`; may be nil or secret.
---@param isSecret KnownFoesIsSecret
---@return integer? id
function ns.Domain.Recap.IdFromLink(link, isSecret)
  if isSecret(link) or type(link) ~= "string" then
    return nil
  end
  local id = link:match("|Hdeath:(%d+)|h")
  return id and tonumber(id)
end
