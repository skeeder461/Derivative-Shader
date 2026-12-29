#include "/lib/Head/RenderScale.glsl"

#if defined RENDER_SCALED && UPSCALE_VIEW == 0
    #if UPSCALE_METHOD == 4
        #include "/program/Post/UpscaleTemporal.frag"
    #elif UPSCALE_METHOD == 3
        #include "/program/Post/UpscaleLanczos.frag"
    #elif UPSCALE_METHOD == 2
        #include "/program/Post/UpscaleNIS.frag"
    #else
        #include "/program/Post/UpscaleEASU.frag"
    #endif
#else
    #include "/program/Post/UpscaleEASU.frag"
#endif
