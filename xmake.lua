-- info to change
local name = "APoseFix"
local author = "monitor221hz"
local description = "SKSE64 Plugin to fix A-Pose issues in Skyrim Special Edition"
local version = "1.0.0"
local license = "GPL-3.0"

-- set minimum xmake version
set_xmakever("2.8.2")

-- Match the Rust static library (serde_hkx_ffi), which uses the dynamic
-- MSVC runtime by default. Set globally before includes/add_requires so
-- packages are synchronized too.
set_runtimes("MD")

-- includes
includes("lib/commonlibsse-ng")

-- set project
set_project(name)
set_version(version)
set_license(license)

-- set defaults
set_languages("c++23")
set_warnings("allextra")

-- set policies
set_policy("package.requires_lock", true)

-- add rules
add_rules("mode.debug", "mode.releasedbg")

-- idk if this even works still but its here just in case
add_rules("plugin.vsxmake.autoupdate")

-- include custom rules
includes("xmake-rules.lua")


-- targets
target(name)
    -- add dependencies to target
    add_deps("commonlibsse-ng")

    -- add commonlibsse-ng plugin
    add_rules("commonlibsse-ng.plugin", {
        name = name,
        author = author,
        description = description
    })

    -- copy a folder named ini to output
    add_rules("template.copy_resources", {
        files = {
            {src = "ini/Settings.ini", dest = string.format("SKSE/Plugins/%s/Settings.ini", name)}
        }
    })

    -- add serde_hkx static library
    add_includedirs("lib/serdehkx")
    add_linkdirs("lib/serdehkx")
    add_links("serde_hkx_ffi")
    -- Rust std library dependencies. synchronization.lib provides
    -- WaitOnAddress, WakeByAddressSingle and WakeByAddressAll, used by
    -- std::sync; kernel32/ntdll cover the rest of the Win32 imports.
    add_syslinks("synchronization", "kernel32", "ntdll", "ws2_32", "userenv", "bcrypt", "advapi32")

    -- add src files
    add_files("src/**.cpp")
    add_headerfiles("src/**.h")
    add_includedirs("src")
    set_pcxxheader("src/pch.h")
