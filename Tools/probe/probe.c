// Hardware probe: opens the glasses through the VITURE SDK and reports what
// actually works on the connected firmware (raw IMU, fused pose, 6DoF).
// Usage: probe <is_6dof 0|1> <seconds> <cache_dir>
#include <math.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include "viture_device_carina.h"
#include "viture_glasses_provider.h"
#include "viture_result.h"

extern const char* GetVersionString(void);
int xr_device_provider_get_glasses_version(XRDeviceProviderHandle handle, char* response, int* length);

static atomic_long imu_count, pose_cb_count, vsync_count, cam_count;
static double imu_first_ts, imu_last_ts;
static float imu_last[6];
static double gyro_sum[3], gyro_sq[3];

static void on_imu(float* imu, double ts) {
    long n = atomic_fetch_add(&imu_count, 1);
    if (n == 0) imu_first_ts = ts;
    imu_last_ts = ts;
    memcpy(imu_last, imu, sizeof(imu_last));
    for (int i = 0; i < 3; i++) {
        gyro_sum[i] += imu[3 + i];
        gyro_sq[i] += (double)imu[3 + i] * imu[3 + i];
    }
}
static void on_pose(float* pose, double ts) { (void)pose; (void)ts; atomic_fetch_add(&pose_cb_count, 1); }
static void on_vsync(double ts) { (void)ts; atomic_fetch_add(&vsync_count, 1); }
static void on_cam(char* l0, char* r0, char* l1, char* r1, double ts, int w, int h) {
    (void)l0; (void)r0; (void)l1; (void)r1; (void)ts;
    if (atomic_fetch_add(&cam_count, 1) == 0) printf("[probe] first camera frame %dx%d\n", w, h);
}

int main(int argc, char** argv) {
    int is6 = argc > 1 ? atoi(argv[1]) : 0;
    int seconds = argc > 2 ? atoi(argv[2]) : 5;
    const char* cache = argc > 3 ? argv[3] : NULL;
    setvbuf(stdout, NULL, _IOLBF, 0);

    printf("[probe] SDK version %s\n", GetVersionString());
    int pid = 0x1104;
    printf("[probe] pid 0x%04x valid=%d\n", pid, xr_device_provider_is_product_id_valid(pid));
    xr_device_provider_set_log_level(3);

    XRDeviceProviderHandle h = xr_device_provider_create(pid);
    printf("[probe] create -> %p, device type %d\n", h, h ? xr_device_provider_get_device_type(h) : -1);
    if (!h) return 1;

    printf("[probe] set_dof_type(%d) -> %d\n", is6, xr_device_provider_set_dof_type_carina(h, is6));
    int rc = xr_device_provider_initialize(h, NULL, cache);
    printf("[probe] initialize -> %d\n", rc);

    char ver[256] = {0};
    int len = sizeof(ver);
    int vrc = xr_device_provider_get_glasses_version(h, ver, &len);
    printf("[probe] glasses firmware -> rc %d, '%s'\n", vrc, ver);

    printf("[probe] register_callbacks -> %d\n",
           xr_device_provider_register_callbacks_carina(h, on_pose, on_vsync, on_imu, on_cam));
    rc = xr_device_provider_start(h);
    printf("[probe] start -> %d\n", rc);

    long ok = 0, fail = 0, unstable = 0, changed = 0;
    int last_rc = 0;
    float prev[7] = {0}, pose[7] = {0};
    for (int i = 0; i < seconds * 100; i++) {
        int status = -1;
        int prc = xr_device_provider_get_gl_pose_carina(h, pose, 0.0, &status);
        if (prc == VITURE_GLASSES_SUCCESS) ok++; else { fail++; last_rc = prc; }
        if (status == 1) unstable++;
        if (memcmp(prev, pose, sizeof(pose)) != 0) changed++;
        memcpy(prev, pose, sizeof(pose));
        if (i % 100 == 99) {
            float n = sqrtf(pose[3]*pose[3] + pose[4]*pose[4] + pose[5]*pose[5] + pose[6]*pose[6]);
            printf("[probe] t=%ds rc=%d status=%d pos=(%.4f %.4f %.4f) q(wxyz)=(%.5f %.5f %.5f %.5f) |q|=%.4f imu=%ld\n",
                   i / 100 + 1, prc, status, pose[0], pose[1], pose[2], pose[3], pose[4], pose[5], pose[6], n,
                   atomic_load(&imu_count));
        }
        usleep(10000);
    }

    long n = atomic_load(&imu_count);
    printf("[probe] pose polls ok=%ld fail=%ld (last rc %d) unstable=%ld distinct=%ld\n", ok, fail, last_rc, unstable, changed);
    printf("[probe] imu samples=%ld rate=%.1f Hz, pose_cb=%ld vsync_cb=%ld camera_cb=%ld\n", n,
           n > 1 ? (n - 1) / (imu_last_ts - imu_first_ts) : 0.0, atomic_load(&pose_cb_count),
           atomic_load(&vsync_count), atomic_load(&cam_count));
    if (n > 1) {
        printf("[probe] last imu a=(%.4f %.4f %.4f) g=(%.5f %.5f %.5f)\n", imu_last[0], imu_last[1], imu_last[2],
               imu_last[3], imu_last[4], imu_last[5]);
        for (int i = 0; i < 3; i++) {
            double m = gyro_sum[i] / n;
            printf("[probe] gyro[%d] mean=%.6f std=%.6f rad/s\n", i, m, sqrt(fabs(gyro_sq[i] / n - m * m)));
        }
    }

    printf("[probe] stop -> %d\n", xr_device_provider_stop(h));
    printf("[probe] shutdown -> %d\n", xr_device_provider_shutdown(h));
    xr_device_provider_destroy(h);
    printf("[probe] done\n");
    return 0;
}
