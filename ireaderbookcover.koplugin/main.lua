-- Publish the current KOReader cover to the iReader firmware's Book mode.
local Device = require("device")
local ok, android = pcall(require, "android")
if not ok or not Device:isAndroid() or android.prop.product ~= "sm07a-ckda" then
    return { disabled = true }
end

local ffi = require("ffi")
local Blitbuffer = require("ffi/blitbuffer")
local FFIUtil = require("ffi/util")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local BookInfo = require("apps/filemanager/filemanagerbookinfo")
local DocSettings = require("docsettings")
local RenderImage = require("ui/renderimage")
local InfoMessage = require("ui/widget/infomessage")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local _ = require("gettext")
require("ffi/posix_h")
require("ui/plugin/insert_menu").add("ireaderbookcover")
local C = ffi.C

local directory = "/data/zhangyue/logo/book"
local setting = "ireader_native_book_cover"
local previous_setting = "ireader_sleep_cover"
local owned_setting = "ireader_native_book_cover_owned"
local action = "com.szzy.ireader.ink.wallpaper.ACTION_LOCK_SCREEN_WALLPAPER_CHANGED"

local function check(jni, value)
    if jni.env[0].ExceptionCheck(jni.env) ~= 0 then
        jni.env[0].ExceptionClear(jni.env)
        error("iReader Android API failed")
    end
    if value == nil then error("iReader Android API returned null") end
    return value
end

local function notifyBook()
    local activity = android.app.activity
    local attached, worked, result = pcall(android.jni.context, android.jni, activity.vm, function(jni)
        local env = jni.env
        if env[0].PushLocalFrame(env, 16) < 0 then
            if env[0].ExceptionCheck(env) ~= 0 then env[0].ExceptionClear(env) end
            return false, "Unable to allocate Android references"
        end
        local success, err = pcall(function()
            local class = check(jni, env[0].FindClass(env, "android/content/Intent"))
            local constructor = check(jni, env[0].GetMethodID(env, class, "<init>", "(Ljava/lang/String;)V"))
            local function string(value) return check(jni, env[0].NewStringUTF(env, value)) end
            local intent = check(jni, env[0].NewObject(env, class, constructor, string(action)))
            check(jni, jni:callObjectMethod(intent, "setPackage", "(Ljava/lang/String;)Landroid/content/Intent;", string("com.szzy.ireader.systemui")))
            check(jni, jni:callObjectMethod(intent, "putExtra", "(Ljava/lang/String;Ljava/lang/String;)Landroid/content/Intent;", string("extra_wallpaper_type"), string("BOOK")))
            check(jni, jni:callObjectMethod(intent, "putExtra", "(Ljava/lang/String;Ljava/lang/String;)Landroid/content/Intent;", string("extra_order_type"), string("FIXED")))
            jni:callVoidMethod(activity.clazz, "sendBroadcast", "(Landroid/content/Intent;)V", intent)
            check(jni, true)
        end)
        if env[0].ExceptionCheck(env) ~= 0 then env[0].ExceptionClear(env) end
        env[0].PopLocalFrame(env, nil)
        return success, err
    end)
    if not attached then return false, worked end
    return worked, result
end

local function int32(value)
    return string.char(value % 256, math.floor(value / 256) % 256,
        math.floor(value / 65536) % 256, math.floor(value / 16777216) % 256)
end

local function isOwned(path)
    if type(path) ~= "string" then return false end
    local name = path:match("^/data/zhangyue/logo/book/(%d+&%d+&ARGB_8888&%d+%.rmb)$")
    return name ~= nil and lfs.symlinkattributes(path, "mode") == "file"
        and FFIUtil.realpath(path) == directory .. "/" .. name
end

local function isLatest(path)
    if not isOwned(path) then return false end
    local modified = lfs.symlinkattributes(path, "modification")
    if not modified then return false end
    for name in lfs.dir(directory) do
        if name ~= "." and name ~= ".." then
            local other = directory .. "/" .. name
            local stamp = lfs.symlinkattributes(other, "modification")
            if other ~= path and stamp and stamp >= modified then return false end
        end
    end
    return true
end

local function writeCover(image, width, height, path)
    local iw, ih = image:getWidth(), image:getHeight()
    local cw = math.min(iw, math.max(1, math.floor(ih * width / height + 0.5)))
    local ch = math.min(ih, math.max(1, math.floor(iw * height / width + 0.5)))
    local crop = image
    if cw ~= iw or ch ~= ih then
        crop = image:viewport(math.floor((iw - cw) / 2), math.floor((ih - ch) / 2), cw, ch)
    end
    local scaled = RenderImage:scaleBlitBuffer(crop, width, height, false)
    local rgba = Blitbuffer.new(width, height, Blitbuffer.TYPE_BBRGB32)
    local worked, err = pcall(function()
        rgba:fill(Blitbuffer.COLOR_WHITE)
        rgba:blitFrom(scaled, 0, 0, 0, 0, width, height)
        local out = assert(io.open(path, "wb"))
        local written, failure = pcall(function()
            -- iReader RAW bitmap: magic, width, height and Android ARGB_8888
            -- enum ordinal, followed by tightly packed RGBA bytes.
            assert(out:write(int32(0x52415742), int32(width), int32(height), int32(3)))
            local data = ffi.cast("const uint8_t *", rgba.data)
            for y = 0, height - 1 do
                assert(out:write(ffi.string(data + y * rgba.stride, width * 4)))
            end
        end)
        local closed, close_error = out:close()
        assert(written, failure)
        assert(closed, close_error)
    end)
    rgba:free()
    if scaled ~= crop then scaled:free() end
    if not worked then error(err, 0) end
end

local function publish(image, width, height)
    assert(C.access(directory, C.W_OK + C.X_OK) == 0, "iReader Book folder is not writable")
    local latest = os.time()
    for name in lfs.dir(directory) do
        if name ~= "." and name ~= ".." then
            local modified = lfs.symlinkattributes(directory .. "/" .. name, "modification")
            latest = math.max(latest, modified or 0)
        end
    end
    local path = string.format("%s/%d&%d&ARGB_8888&%.0f.rmb", directory, width, height, (latest + 1) * 1000)
    assert(not lfs.symlinkattributes(path), "Book cover target already exists")
    local template = directory .. "/.koreader_book_XXXXXX.tmp"
    local buffer = ffi.new("char[?]", #template + 1, template)
    local fd = C.mkstemps(buffer, 4)
    assert(fd >= 0, "Cannot create iReader Book cover")
    C.close(fd)
    local draft = ffi.string(buffer)
    local worked, err = pcall(function()
        writeCover(image, width, height, draft)
        assert(lfs.touch(draft, latest + 1, latest + 1))
        local opened = C.open(draft, C.O_RDWR)
        assert(opened >= 0, "Cannot reopen iReader Book cover")
        local readable = C.fchmod(opened, 420) == 0
        local synced = FFIUtil.fsyncOpenedFile(tonumber(opened), true)
        C.close(opened)
        assert(readable and synced, "Cannot finalize iReader Book cover")
        assert(os.rename(draft, path))
    end)
    if not worked then os.remove(draft); error(err, 0) end
    local old = G_reader_settings:readSetting(owned_setting)
    G_reader_settings:saveSetting(owned_setting, path)
    if old ~= path and isOwned(old) then os.remove(old) end
    local notified, notify_error = notifyBook()
    if not notified then logger.warn("iReader Book screensaver broadcast:", notify_error) end
    return path
end

local Cover = WidgetContainer:extend{ name = "ireaderbookcover" }
function Cover:init()
    -- Migrate the old Custom-mode integration only if it was enabled.
    if G_reader_settings:readSetting(setting) == nil and G_reader_settings:isTrue(previous_setting) then
        G_reader_settings:saveSetting(previous_setting, false)
        G_reader_settings:saveSetting(setting, true)
    end
    self.ui.menu:registerToMainMenu(self)
end

function Cover:updateCover()
    local document = self.document
    if not document or not G_reader_settings:isTrue(setting) then return end
    UIManager:nextTick(function()
        if self.document ~= document or not G_reader_settings:isTrue(setting) then return end
        local image_path = DocSettings:findCustomCoverFile(document.file) or document.file
        local sw, sh = Device.screen:getScreenWidth(), Device.screen:getScreenHeight()
        local width, height = math.min(sw, sh), math.max(sw, sh)
        local key = table.concat({ document.file, image_path, tostring(lfs.attributes(image_path, "modification")), width, height }, "\n")
        local old = G_reader_settings:readSetting(owned_setting)
        if self.last_key == key and isLatest(old) then return end
        local image = BookInfo:getCoverImage(document)
        if not image then return end
        local worked, result = pcall(publish, image, width, height)
        image:free()
        if worked then
            self.last_key = key
            logger.info("iReader Book screensaver: cover published", result)
        else
            logger.warn("iReader Book screensaver:", result)
            UIManager:show(InfoMessage:new{ text = _("Could not update the iReader Book screensaver."), timeout = 8 })
        end
    end)
end

function Cover:onReaderReady() self.document = self.ui.document; self:updateCover() end
function Cover:onResume() self:updateCover() end
function Cover:onCloseDocument() self.document = nil end
function Cover:addToMainMenu(items)
    items.ireaderbookcover = {
        text = _("iReader Book screensaver"),
        checked_func = function() return G_reader_settings:isTrue(setting) end,
        help_text = _("Use the current book cover with the iReader Book screensaver. Select Book in the iReader screensaver settings."),
        callback = function()
            G_reader_settings:flipNilOrFalse(setting)
            if G_reader_settings:isTrue(setting) then
                G_reader_settings:saveSetting(previous_setting, false)
                self.last_key = nil
                self:updateCover()
            end
        end,
    }
end
return Cover
