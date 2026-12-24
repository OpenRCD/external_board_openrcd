# OpenRCD AC8257 libhybris + PowerVR GE8300 runtime environment
export HYBRIS_LD_LIBRARY_PATH="/vendor/lib64:/vendor/lib64/egl:/vendor/lib64/hw:/system/lib64:/system/lib64/vndk-sp-28:/system/lib64/vndk-28:/system/lib64/egl"
export LIBEGL="${LIBEGL:-libEGL_mtk.so}"
export LIBGLESV1="${LIBGLESV1:-libGLESv1_CM_mtk.so}"
export LIBGLESV2="${LIBGLESV2:-libGLESv2_mtk.so}"
export HYBRIS_EGLPLATFORM="${HYBRIS_EGLPLATFORM:-null}"
export EGL_PLATFORM="${EGL_PLATFORM:-null}"
