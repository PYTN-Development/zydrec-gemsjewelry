-- Core bootstrapper for resource-level concerns that should stay outside feature modules.
-- Module-specific runtime behavior belongs under modules/<module-name>.

-- Resource modules are declared centrally so the bootstrapper can validate dependencies.
local modules = {
    {
        name = 'zydrec-gemsjewelry',
        resourceName = 'zydrec-gemsjewelry',
        enabled = ServerConfig.Enabled == true,
        enabledConfigName = 'ServerConfig.Enabled',
        dependencyCheckDelay = 30000,
    },
}

ResourceModules = ResourceModules or {}
ResourceModules.enabled = {}

-- Cache enabled modules for cheap lookups from feature files.
for _, module in ipairs(modules) do
    ResourceModules.enabled[module.name] = module.enabled == true
end

-- Public helper used by module files before registering events or exports.
function IsResourceModuleEnabled(moduleName)
    return ResourceModules.enabled[moduleName] == true
end

ZydrecGemsJewelryEnabled = IsResourceModuleEnabled('zydrec-gemsjewelry')

-- Warns server owners when the folder/resource name changed from the supported name.
local function warnIfResourceRenamed()
    local currentResourceName = GetCurrentResourceName()
    if currentResourceName == 'zydrec-robbery-lib' then return end

    print(('[%s] WARNING: This resource was started as "%s", but it should be named "%s". Some exports, events or integrations may not work correctly when the resource name is changed.'):format(
        'zydrec-robbery-lib',
        currentResourceName,
        'zydrec-robbery-lib'
    ))
end

-- Warns when a configured external resource is not actually started.
local function warnIfModuleResourceMissing(module)
    if not IsResourceModuleEnabled(module.name) then return end

    local state = GetResourceState(module.resourceName)
    if state == 'started' then return end

    print(('[%s] WARNING: %s is true, but resource "%s" was not found as started for module "%s". This can happen when the script is not started or has been renamed. Current state: %s'):format(
        'zydrec-robbery-lib',
        module.enabledConfigName,
        module.resourceName,
        module.name,
        state or 'unknown'
    ))
end

-- Defers dependency warnings so normal server startup order does not cause false positives.
local function scheduleModuleResourceChecks()
    for _, module in ipairs(modules) do
        SetTimeout(module.dependencyCheckDelay or 30000, function()
            warnIfModuleResourceMissing(module)
        end)
    end
end

-- Run the name check when this resource finishes starting.
AddEventHandler('onServerResourceStart', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end

    warnIfResourceRenamed()

    -- Delay module dependency checks until after normal server.cfg resource startup has settled.
    scheduleModuleResourceChecks()
end)
