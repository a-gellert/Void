"""Start the installed Blender MCP add-on in a GUI Blender session."""
import bpy

try:
    bpy.ops.preferences.addon_enable(module="blender_mcp")
    print("MCP addon enabled")
except Exception as exc:  # pragma: no cover - diagnostic for the agent
    print("MCP addon enable failed:", exc)

scene = bpy.context.scene
try:
    scene.blendermcp_auto_start_server = True
    scene.blendermcp_port = 9876
except Exception as exc:
    print("MCP scene props unavailable:", exc)

# The add-on registers its own timer that starts the TCP server in GUI mode.
print("VOID_MCP_READY")
