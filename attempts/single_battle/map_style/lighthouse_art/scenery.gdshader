shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

#include "../../camera/screen_dither.gdshaderinc"
#include "../../fx/spatial_color.gdshaderinc"

instance uniform float occlusion_opacity = 1.0;

void fragment() {
	if (occlusion_opacity < 1.0 && screen_dither(FRAGCOORD.xy) >= occlusion_opacity) {
		discard;
	}
	ALBEDO = spatial_output_color(COLOR.rgb);
}
