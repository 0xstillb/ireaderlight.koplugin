-- Ocean 5 Pro exposes its two frontlight channels through the iReader binder.
-- Keep this separate from KOReader's Android launcher so upstream updates do
-- not need a device-specific launcher patch.
local Device = require("device")
local ok, android = pcall(require, "android")
if not ok or not Device:isAndroid() or android.prop.product ~= "sm07a-ckda" then
    return { disabled = true }
end

local ffi = require("ffi")
local logger = require("logger")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local _ = require("gettext")
require("ui/plugin/insert_menu").add("ireaderlight")

local max_channel = 255
local warm_path = "/sys/class/backlight/lm3630a_leda/actual_brightness"
local cold_path = "/sys/class/backlight/lm3630a_ledb/actual_brightness"

local function checked(jni, value)
    if jni.env[0].ExceptionCheck(jni.env) ~= 0 then
        jni.env[0].ExceptionClear(jni.env)
        error("iReader Android service call failed")
    end
    if value == nil then error("iReader Android service unavailable") end
    return value
end

-- Catch errors inside JNI:context so its JVM thread is always detached.
local function withService(callback)
    local attached, success, result = pcall(android.jni.context, android.jni, android.app.activity.vm, function(jni)
        local env = jni.env
        if env[0].PushLocalFrame(env, 32) < 0 then
            if env[0].ExceptionCheck(env) ~= 0 then env[0].ExceptionClear(env) end
            return false, "Cannot allocate Android local references"
        end
        local worked, value = pcall(function()
            local class = checked(jni, env[0].FindClass(env, "android/os/ServiceManager"))
            local get = checked(jni, env[0].GetStaticMethodID(env, class, "getService", "(Ljava/lang/String;)Landroid/os/IBinder;"))
            local name = checked(jni, env[0].NewStringUTF(env, "ireader"))
            local binder = checked(jni, env[0].CallStaticObjectMethod(env, class, get, name))
            return callback(jni, binder)
        end)
        if env[0].ExceptionCheck(env) ~= 0 then env[0].ExceptionClear(env) end
        env[0].PopLocalFrame(env, nil)
        return worked, value
    end)
    if not attached then return false, success end
    return success, result
end

local function setChannel(jni, binder, code, value)
    local env = jni.env
    local data = checked(jni, jni:callStaticObjectMethod("android/os/Parcel", "obtain", "()Landroid/os/Parcel;"))
    local reply = checked(jni, jni:callStaticObjectMethod("android/os/Parcel", "obtain", "()Landroid/os/Parcel;"))
    local token = checked(jni, env[0].NewStringUTF(env, "android.os.IIreaderManager"))
    jni:callVoidMethod(data, "writeInterfaceToken", "(Ljava/lang/String;)V", token)
    checked(jni, true)
    jni:callVoidMethod(data, "writeInt", "(I)V", ffi.new("int32_t", value))
    checked(jni, true)
    local sent = checked(jni, jni:callBooleanMethod(binder, "transact", "(ILandroid/os/Parcel;Landroid/os/Parcel;I)Z",
        ffi.new("int32_t", code), data, reply, ffi.new("int32_t", 0)))
    if not sent then error("iReader rejected frontlight transaction") end
    jni:callVoidMethod(reply, "readException", "()V")
    checked(jni, true)
    jni:callVoidMethod(data, "recycle", "()V")
    jni:callVoidMethod(reply, "recycle", "()V")
    return true
end

-- Transaction numbers belong to the firmware, not to Android. Refuse to
-- install the hooks if a firmware update assigns either number to another API.
local function verifyTransactions(jni)
    local env = jni.env
    local class = checked(jni, env[0].FindClass(env, "android/os/IIreaderManager$Stub"))
    local method = checked(jni, env[0].GetStaticMethodID(env, class, "getDefaultTransactionName", "(I)Ljava/lang/String;"))
    for code, expected in pairs({ [39] = "setColdBrightness", [40] = "setWarmBrightness" }) do
        local name = checked(jni, env[0].CallStaticObjectMethod(env, class, method, ffi.new("int32_t", code)))
        if jni:to_string(name) ~= expected then error("iReader frontlight API changed") end
    end
    return true
end

local function readChannel(path)
    local file = io.open(path, "r")
    if not file then return nil end
    local value = file:read("*number")
    file:close()
    if not value or value < 0 or value > max_channel then return nil end
    return value
end

local function readLight()
    local warm, cold = readChannel(warm_path), readChannel(cold_path)
    if not warm or not cold then return nil end
    local total = warm + cold
    local intensity = math.min(100, math.floor(total * 100 / max_channel + 0.5))
    if total > 0 then intensity = math.max(1, intensity) end
    local warmth = total > 0 and math.floor(warm * 100 / total + 0.5) or nil
    return intensity, warmth
end

local function readSystemInt(key, secure)
    local success, value = withService(function(jni)
        local env = jni.env
        local resolver = checked(jni, jni:callObjectMethod(android.app.activity.clazz,
            "getContentResolver", "()Landroid/content/ContentResolver;"))
        local name = checked(jni, env[0].NewStringUTF(env, key))
        local number = jni:callStaticIntMethod(secure and "android/provider/Settings$Secure" or "android/provider/Settings$System", "getInt",
            "(Landroid/content/ContentResolver;Ljava/lang/String;I)I", resolver, name, ffi.new("int32_t", -1))
        return checked(jni, number)
    end)
    if success and value >= 0 then return value end
end

local failure_reported = false
local function setChannels(cold, warm)
    local worked, err = withService(function(jni, binder)
        -- Limit temporary over-brightness when moving from one color to another.
        local current_warm = readChannel(warm_path) or 0
        if warm < current_warm then
            setChannel(jni, binder, 40, warm)
            setChannel(jni, binder, 39, cold)
        else
            setChannel(jni, binder, 39, cold)
            setChannel(jni, binder, 40, warm)
        end
        return true
    end)
    if not worked then
        logger.warn("iReader frontlight failed:", err)
        if not failure_reported then
            failure_reported = true
            UIManager:show(require("ui/widget/infomessage"):new{
                text = _("iReader frontlight control failed. Check the device firmware and restart KOReader."),
            })
        end
    else
        failure_reported = false
    end
    return worked
end

local function setLight(intensity, warmth)
    local total = math.floor(max_channel * intensity / 100 + 0.5)
    local warm = math.floor(total * warmth / 100 + 0.5)
    return setChannels(total - warm, warm)
end

-- The vendor maps its saved preset levels through the active framework overlay
-- and a per-device power calibration table, rather than using linear PWM.
local function presetCalibration()
    local file = io.open("/system/EinkRes/all255_bright.json", "r")
    if not file then return nil end
    local data = file:read("*all")
    file:close()
    local parsed, calibration = pcall(require("rapidjson").decode, data)
    if not parsed or type(calibration) ~= "table" or type(calibration.datanum255) ~= "table"
        or type(calibration.datacold255) ~= "table" then return nil end
    local available, powers = withService(function(jni)
        local env = jni.env
        local resources = checked(jni, jni:callObjectMethod(android.app.activity.clazz, "getResources", "()Landroid/content/res/Resources;"))
        local values = checked(jni, jni:callObjectMethod(resources, "getStringArray", "(I)[Ljava/lang/String;", ffi.new("int32_t", 0x01070007)))
        local length = env[0].GetArrayLength(env, values)
        local result = {}
        for i = 0, length - 1 do
            local entry = checked(jni, env[0].GetObjectArrayElement(env, values, i))
            result[#result + 1] = assert(tonumber(jni:to_string(entry)))
            env[0].DeleteLocalRef(env, entry)
        end
        return result
    end)
    if not available or #powers ~= 31 or #calibration.datanum255 ~= #calibration.datacold255 then return nil end
    calibration.powers = powers
    return calibration
end

local function presetChannels(cold_level, warm_level, calibration)
    if cold_level < 0 or cold_level > 30 or warm_level < 0 or warm_level > 30 then return nil end
    local total = calibration.powers[cold_level + 1]
    local inverted = readSystemInt("accessibility_display_inversion_enabled", true) == 1
    if inverted then total = math.floor(total / 5 * 10000 + 0.5) / 10000 end
    local ratio = math.floor(warm_level / 30 * 10000 + 0.5) / 10000
    local warm_power = math.floor(total * ratio * 10000 + 0.5) / 10000
    local cold_power = total - warm_power
    local minimum = tonumber(calibration.datacold255[2])
    if not minimum then return nil end
    if cold_power < minimum then
        if inverted and cold_power < minimum / 5 then
            cold_power = 0
            warm_power = total
        elseif warm_level == 0 then
            warm_power = 0
            cold_power = total
        else
            cold_power = total
        end
    end
    local function nearest(target)
        local best, distance = nil, math.huge
        for i, raw in ipairs(calibration.datacold255) do
            local power = tonumber(raw)
            local value = tonumber(calibration.datanum255[i])
            if not power or not value or value < 0 or value > max_channel then return nil end
            local delta = math.abs(power - target)
            if delta < distance then best, distance = value, delta end
        end
        if best == 0 and target > 0 then return tonumber(calibration.datanum255[2]) end
        return best
    end
    return nearest(cold_power), nearest(warm_power)
end

local Light = WidgetContainer:extend{ name = "ireaderlight" }
local presets = {
    { text = _("Light off"), off = true },
    { text = _("Daytime"), cold = "light_day_cold_level", warm = "light_day_warm_level", default_cold = 9, default_warm = 0 },
    { text = _("Night"), cold = "light_night_cold_level", warm = "light_night_warm_level", default_cold = 6, default_warm = 0 },
    { text = _("Quilt"), cold = "light_quilt_cold_level", warm = "light_quilt_warm_level", default_cold = 5, default_warm = 3 },
    { text = _("Custom"), cold = "self_cold_level", warm = "self_warm_level" },
}

function Light:applyPreset(preset)
    local power = Device.powerd
    if preset.off then
        power:turnOffFrontlight()
        power:updateResumeFrontlightState()
        return
    end
    local cold = readSystemInt(preset.cold) or preset.default_cold
    local warm = readSystemInt(preset.warm) or preset.default_warm
    local calibration = presetCalibration()
    local cold_pwm, warm_pwm
    if cold and warm and calibration then cold_pwm, warm_pwm = presetChannels(cold, warm, calibration) end
    if cold_pwm == nil or warm_pwm == nil or not setChannels(cold_pwm, warm_pwm) then
        UIManager:show(require("ui/widget/infomessage"):new{ text = _("Could not apply the iReader light preset.") })
        return
    end
    self.sync()
    power:updateResumeFrontlightState()
    power:stateChanged()
    logger.info("iReader frontlight preset:", preset.text, cold, warm, cold_pwm, warm_pwm)
end

function Light:addToMainMenu(menu_items)
    local options = {}
    for _, preset in ipairs(presets) do
        options[#options + 1] = { text = preset.text, callback = function() self:applyPreset(preset) end }
    end
    menu_items.ireaderlight = { text = _("iReader light presets"), sub_item_table = options }
end

function Light:init()
    local intensity, warmth = readLight()
    local available = withService(verifyTransactions)
    if intensity == nil or not available then
        logger.warn("iReader frontlight: device service or light channels unavailable")
        return
    end

    local power = Device.powerd
    power._ireader_original_turn_on = power._ireader_original_turn_on or power.turnOnFrontlight
    local function sync()
        local current, color = readLight()
        if current == nil then return end
        if current > 0 then power.fl_intensity = current end
        if color ~= nil then power.fl_warmth = color end
        power.is_fl_on = current > 0
    end

    Device.hasNaturalLight = function() return true end
    Device.hasNaturalLightMixer = function() return true end
    power.fl_min, power.fl_max = 0, 100
    power.fl_warmth_min, power.fl_warmth_max, power.warmth_scale = 0, 100, 1
    power.fl_intensity = intensity > 0 and intensity or G_reader_settings:readSetting("ireaderlight_last_intensity", 20)
    power.fl_warmth = warmth or G_reader_settings:readSetting("ireaderlight_last_warmth", 0)
    power.is_fl_on = intensity > 0
    power.frontlightIntensityHW = function() return readLight() or 0 end
    power.frontlightWarmthHW = function(self) local _, color = readLight(); return color or self.fl_warmth end
    power.isFrontlightOnHW = function() local current = readLight(); return current ~= nil and current > 0 end
    power.setIntensityHW = function(self, value)
        if value > 0 then G_reader_settings:saveSetting("ireaderlight_last_intensity", value) end
        setLight(value, self.fl_warmth)
        self:_decideFrontlightState()
    end
    power.setWarmthHW = function(self, value)
        G_reader_settings:saveSetting("ireaderlight_last_warmth", value)
        if self:isFrontlightOn() then setLight(self.fl_intensity, value) end
    end
    power.turnOffFrontlightHW = function() setLight(0, power.fl_warmth); return false end
    power.turnOnFrontlightHW = function(self) setLight(self.fl_intensity, self.fl_warmth); return false end
    power.turnOnFrontlight = function(self, callback)
        if self.fl_intensity == 0 then
            self.fl_intensity = G_reader_settings:readSetting("ireaderlight_last_intensity", 20)
        end
        return self:_ireader_original_turn_on(callback)
    end
    Device.showLightDialog = function()
        sync()
        local FrontLightWidget = require("ui/widget/frontlightwidget")
        UIManager:show(FrontLightWidget:new{})
    end
    self.sync = sync
    self.ui.menu:registerToMainMenu(self)
    logger.info("iReader frontlight: controller enabled")
end

function Light:onResume()
    if self.sync then self.sync() end
end

return Light
