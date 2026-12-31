#include "GlassesBridge.h"

#include <math.h>
#include <os/lock.h>
#include <string.h>

#include "viture_device_carina.h"
#include "viture_glasses_provider.h"
#include "viture_protocol_public.h"
#include "viture_result.h"

extern const char* GetVersionString(void);
int xr_device_provider_get_glasses_version(XRDeviceProviderHandle handle, char* response, int* length);

#define HISTORY_CAPACITY 1024
#define BLOCK_SAMPLES 10
#define SPEED_TAU 0.025
#define BIAS_TAU 4.0
#define BIAS_GATE 0.05f

static os_unfair_lock gLock = OS_UNFAIR_LOCK_INIT;
static WHImuState gState;
static double gFirstTimestamp, gPrevTimestamp;
static float gSmoothed[3];
static float gHistory[HISTORY_CAPACITY];
static uint64_t gHistoryCount;
static double gBlockSum;
static int gBlockFill;

static void reset_state(void) {
    os_unfair_lock_lock(&gLock);
    memset(&gState, 0, sizeof(gState));
    memset(gSmoothed, 0, sizeof(gSmoothed));
    gFirstTimestamp = gPrevTimestamp = 0;
    gHistoryCount = 0;
    gBlockSum = 0;
    gBlockFill = 0;
    os_unfair_lock_unlock(&gLock);
}

static void on_imu(float* imu, double timestamp) {
    os_unfair_lock_lock(&gLock);
    double dt = gState.imuCount == 0 ? 0.001 : timestamp - gPrevTimestamp;
    if (gState.imuCount == 0) gFirstTimestamp = timestamp;
    if (dt <= 0 || dt > 0.1) dt = 0.001;
    gPrevTimestamp = timestamp;
    gState.imuCount++;
    if (gState.imuCount > 1 && timestamp > gFirstTimestamp)
        gState.imuRate = (double)(gState.imuCount - 1) / (timestamp - gFirstTimestamp);

    float speedAlpha = (float)(dt / (SPEED_TAU + dt));
    float biasAlpha = (float)(dt / (BIAS_TAU + dt));
    double blockSq = 0, smoothedSq = 0;
    for (int i = 0; i < 3; i++) {
        float g = imu[3 + i];
        gState.gyro[i] = g;
        float corrected = g - gState.gyroBias[i];
        gSmoothed[i] += speedAlpha * (corrected - gSmoothed[i]);
        smoothedSq += (double)gSmoothed[i] * gSmoothed[i];
        blockSq += (double)corrected * corrected;
    }
    gState.angularSpeed = (float)sqrt(smoothedSq);
    if (gState.angularSpeed < BIAS_GATE)
        for (int i = 0; i < 3; i++) gState.gyroBias[i] += biasAlpha * (gState.gyro[i] - gState.gyroBias[i]);

    gBlockSum += blockSq;
    if (++gBlockFill == BLOCK_SAMPLES) {
        gHistory[gHistoryCount % HISTORY_CAPACITY] = (float)sqrt(gBlockSum / BLOCK_SAMPLES);
        gHistoryCount++;
        gBlockSum = 0;
        gBlockFill = 0;
    }
    os_unfair_lock_unlock(&gLock);
}

static void on_vsync(double timestamp) {
    (void)timestamp;
}

const char* wh_sdk_version(void) { return GetVersionString(); }

int wh_product_supported(int productId) { return xr_device_provider_is_product_id_valid(productId); }

WHHandle wh_open(int productId, int is6dof, const char* cacheDir, int* rc, char* firmware, int firmwareCapacity) {
    int code = VITURE_GLASSES_ERROR_UNKNOWN;
    if (firmware && firmwareCapacity > 0) firmware[0] = 0;
    xr_device_provider_set_log_level(1);
    XRDeviceProviderHandle handle = xr_device_provider_create(productId);
    if (!handle) {
        if (rc) *rc = VITURE_GLASSES_ERROR_USB_UNAVAILABLE;
        return NULL;
    }
    reset_state();
    xr_device_provider_set_dof_type_carina(handle, is6dof ? 1 : 0);
    code = xr_device_provider_initialize(handle, NULL, cacheDir);
    if (code == VITURE_GLASSES_SUCCESS) {
        if (firmware && firmwareCapacity > 1) {
            int length = firmwareCapacity - 1;
            if (xr_device_provider_get_glasses_version(handle, firmware, &length) == VITURE_GLASSES_SUCCESS &&
                length >= 0 && length < firmwareCapacity)
                firmware[length] = 0;
            firmware[firmwareCapacity - 1] = 0;
        }
        xr_device_provider_register_callbacks_carina(handle, NULL, on_vsync, on_imu, NULL);
        code = xr_device_provider_start(handle);
    }
    if (rc) *rc = code;
    if (code != VITURE_GLASSES_SUCCESS) {
        xr_device_provider_shutdown(handle);
        xr_device_provider_destroy(handle);
        return NULL;
    }
    return handle;
}

int wh_pose(WHHandle handle, double predictSeconds, WHPose* out) {
    float pose[7] = {0, 0, 0, 1, 0, 0, 0};
    int status = 1;
    int rc = xr_device_provider_get_gl_pose_carina(handle, pose, predictSeconds, &status);
    out->px = pose[0]; out->py = pose[1]; out->pz = pose[2];
    out->qw = pose[3]; out->qx = pose[4]; out->qy = pose[5]; out->qz = pose[6];
    out->status = status;
    out->rc = rc;
    return rc;
}

void wh_imu_state(WHImuState* out) {
    os_unfair_lock_lock(&gLock);
    *out = gState;
    os_unfair_lock_unlock(&gLock);
}

int wh_gyro_history(float* out, int capacity) {
    os_unfair_lock_lock(&gLock);
    uint64_t available = gHistoryCount < HISTORY_CAPACITY ? gHistoryCount : HISTORY_CAPACITY;
    int count = (int)(available < (uint64_t)capacity ? available : (uint64_t)capacity);
    uint64_t start = gHistoryCount - (uint64_t)count;
    for (int i = 0; i < count; i++) out[i] = gHistory[(start + (uint64_t)i) % HISTORY_CAPACITY];
    os_unfair_lock_unlock(&gLock);
    return count;
}

int wh_level(WHHandle handle, int kind) {
    if (!handle) return -1;
    return kind == VITURE_VALUE_ID_VOLUME ? xr_device_provider_get_volume_level(handle)
                                          : xr_device_provider_get_brightness_level(handle);
}

int wh_level_max(WHHandle handle, int kind) {
    int maximum = 0;
    if (!handle || xr_device_provider_get_value_max(handle, kind, &maximum) != VITURE_GLASSES_SUCCESS) return -1;
    return maximum;
}

int wh_set_level(WHHandle handle, int kind, int level) {
    if (!handle) return -1;
    return kind == VITURE_VALUE_ID_VOLUME ? xr_device_provider_set_volume_level(handle, level)
                                          : xr_device_provider_set_brightness_level(handle, level);
}

void wh_close(WHHandle handle) {
    if (!handle) return;
    xr_device_provider_stop(handle);
    xr_device_provider_shutdown(handle);
    xr_device_provider_destroy(handle);
}

#include "viture_camera_provider.h"

int wh_camera_ids(int productID, int* vendorID, int* cameraProductID) {
    int vid = xr_camera_provider_get_camera_vid(productID);
    int pid = xr_camera_provider_get_camera_pid(productID);
    if (vid <= 0 || pid <= 0) return -1;
    *vendorID = vid;
    *cameraProductID = pid;
    return 0;
}
