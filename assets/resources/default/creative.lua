Main.bind_key("open_item_menu", "i")
Main.bind_key("rotate_left", "shift+r")
Main.bind_key("rotate_right", "r")
Main.bind_key("cancel_selection", "q")

local creative_enabled = false

local open_block_menu_label = Main.ui.label("open block menu: " .. Main.get_bind_key("open_item_menu"))
open_block_menu_label:set_align("right")
open_block_menu_label:set_position(Vector2.new(1, 0))
Main.ui.add_child(open_block_menu_label)
open_block_menu_label:hide()

selected_item = nil

local block_preview_anchor = Main.ui.node3d("BlockPreviewAnchor")
block_preview_anchor:hide()
block_preview_anchor:set_position(Vector3.new(0, 0, 0))
block_preview_anchor:set_rotation_degrees(Vector3.new(0, 0, 0))
block_preview_anchor:set_scale(Vector3.new(1, 1, 1))

local block_menu_modal = Main.ui.modal("block_menu")
Main.ui.add_child(block_menu_modal)
local block_menu_window = Main.ui.window("Block selection", true)
block_menu_modal:add_child(block_menu_window)
local block_menu_tabs = Main.ui.tabs()
block_menu_window:add_child(block_menu_tabs)

local function toggle_block_menu()
    if not creative_enabled then
        return
    end
    local was_visible = block_menu_modal:is_visible()
    block_menu_modal:toggle()
    if was_visible then
        block_menu_window:hide()
        Main.ui.hide_mouse()
    else
        block_menu_window:show()
        Main.ui.show_mouse()
    end
end

local block_hover_template = "[font_size=14][color=#CDCDCD]#%s %s[/color]\n[font_size=10][color=#8B8B8B]Content: %s[/color][/font_size]"
local current_preview_mesh = nil

local function to_block_position(position)
    return {
        x = math.floor(position.x),
        y = math.floor(position.y),
        z = math.floor(position.z),
    }
end

local block_selection = Main.ui.create_box_mesh("Selection")
block_selection:set_material_override(Main.ui.load_material("res://assets/block_selector_material.tres"))
block_selection:hide()
block_selection:set_position(Vector3.new(0, 0, 0))
block_selection:set_rotation_degrees(Vector3.new(0, 0, 0))
block_selection:set_scale(Vector3.new(1, 1, 1))

Main.register_event("server_script_event", function(event)
    if event.plugin_slug ~= "world-edit" or event.slug ~= "toggle_creative" then
        return
    end

    creative_enabled = not creative_enabled
    if creative_enabled then
        open_block_menu_label:show()
        Main.print("Creative enabled")
    else
        open_block_menu_label:hide()
        local was_visible = block_menu_modal:is_visible()
        block_menu_modal:hide()
        block_menu_window:hide()
        selected_item = nil
        current_preview_mesh = nil
        block_preview_anchor:clear_children()
        block_preview_anchor:hide()
        block_selection:hide()
        if was_visible and not Main.ui.is_console_active() then
            Main.ui.hide_mouse()
        end
        Main.print("Creative disabled")
    end
end)

for _, category in ipairs(Main.blocks.categories()) do
    local tab = block_menu_tabs:add_tab(category, category)
    local scroll = Main.ui.scroll()
    local flow = Main.ui.flow()
    tab:add_child(scroll)
    scroll:add_child(flow)

    for _, block in ipairs(Main.blocks.list({ category = category })) do
        local icon = Main.blocks.icon(block.id)
        icon:set_hover_text(string.format(block_hover_template, tostring(block.id), tostring(block.slug), tostring(block.content)))
        icon:on("clicked", function(clicked_block_id)
            if not creative_enabled then
                return
            end
            selected_item = BlockDataInfo.new(block.id)
            local mesh = Main.blocks.mesh(block.id)
            mesh:set_preview_color({ r = 0, g = 1, b = 0 }, 0.5)
            if selected_item ~= nil and selected_item.face ~= nil then
                mesh:set_face_rotation(selected_item.face)
            end
            current_preview_mesh = mesh
            block_preview_anchor:clear_children()
            block_preview_anchor:show()
            block_preview_anchor:add_child(mesh)
            toggle_block_menu()
        end)
        flow:add_child(icon)
    end
end

block_menu_window:hide()

Main.register_event("look_at_event", function(look_at)
    if not creative_enabled or look_at == nil then
        block_selection:hide()
        block_preview_anchor:hide()
        return
    end

    block_selection:show()
    block_selection:set_global_position(look_at.selected_block + Vector3.new(0.5, 0.5, 0.5))

    if selected_item == nil then
        block_preview_anchor:hide()
        return
    end

    if current_preview_mesh == nil then
        local mesh = Main.blocks.mesh(selected_item.id)
        mesh:set_preview_color({ r = 0, g = 1, b = 0 }, 0.5)
        if selected_item.face ~= nil then
            mesh:set_face_rotation(selected_item.face)
        end
        current_preview_mesh = mesh
        block_preview_anchor:clear_children()
        block_preview_anchor:add_child(mesh)
    end

    block_preview_anchor:show()
    block_preview_anchor:set_global_position(look_at.place_block + Vector3.new(0.5, 0.5, 0.5))
end)

Main.register_event("player_action_event", function(event)
    if not creative_enabled or Main.ui.is_any_modal_active() then
        return
    end

    if event.hit ~= nil then
        if event.action_type == "main" then
            if selected_item ~= nil then
                local slug = "modify_block"
                Main.send_network_event(slug, {
                    position = to_block_position(event.hit.place_block),
                    new_block_info = selected_item,
                })
            end
        elseif event.action_type == "second" then
            local slug = "modify_block"
            Main.send_network_event(slug, {
                position = to_block_position(event.hit.selected_block),
                new_block_info = nil,
            })
        end
    end
end)

Main.register_event("input_action_pressed_event", function(event)
    if not creative_enabled then
        return
    end
    if event.action == "open_item_menu" then
        toggle_block_menu()
    elseif event.action == "escape" then
        if block_menu_modal:is_visible() then
            toggle_block_menu()
        end
    elseif event.action == "rotate_left" then
        if selected_item ~= nil then
            selected_item.face = selected_item.face:rotate_left()
            if current_preview_mesh ~= nil then
                current_preview_mesh:set_face_rotation(selected_item.face)
            end
        end
    elseif event.action == "rotate_right" then
        if selected_item ~= nil then
            selected_item.face = selected_item.face:rotate_right()
            if current_preview_mesh ~= nil then
                current_preview_mesh:set_face_rotation(selected_item.face)
            end
        end
    elseif event.action == "cancel_selection" then
        selected_item = nil
        current_preview_mesh = nil
        block_preview_anchor:clear_children()
        block_preview_anchor:hide()
        block_menu_window:hide()
    end
end)
