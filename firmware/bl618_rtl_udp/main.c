// SPDX-License-Identifier: GPL-2.0-or-later
//
// rtl_tcp over Wi-Fi on an Ai-Thinker Ai-M61-32S (BL618): an RTL-SDR on the module's
// USB host port, an rtl_tcp client app on the far side of the Wi-Fi. See README.md.

#include <stdint.h>
#include <stdio.h>

#include "FreeRTOS.h"
#include "task.h"

#include "board.h"
#include "bflb_uart.h"

#include "led.h"
#include "rtl_tcp_server.h"
#include "rtl_usb.h"
#include "wifi_link.h"

extern void shell_init_with_task(struct bflb_device_s *shell);

// Stop the unused chip-to-chip interface (CCI): hold it in reset (GLB swrst_s1 bit 8) and
// gate its clock (GLB cgen_m bit 4, CGEN_M_CCI). Left running, its floating inputs pick up
// activity on the UART pins and it writes a zero to PSRAM at 0xa8201300 every few minutes.
// This is Bouffalo's fix (bouffalo_sdk#272), which SDKs after the pinned one make in
// System_Post_Init; it is here so the pinned SDK stays unmodified.
static void cci_disable(void)
{
    *(volatile uint32_t *)(uintptr_t)0x20000544u |= (1u << 8);
    *(volatile uint32_t *)(uintptr_t)0x20000580u &= ~(1u << 4);
}

int main(void)
{
    cci_disable();
    board_init();
    // The SDK's shell on UART0, so the Wi-Fi manager's own commands (wifi_sta_connect,
    // wifi_scan, ...) are there for diagnosis alongside this firmware's log.
    shell_init_with_task(bflb_device_get_by_name("uart0"));

    printf("\r\nbl618_rtl_udp: RTL-SDR over Wi-Fi\r\n");
    led_init();

    if (wifi_link_start() != 0) {
        printf("Wi-Fi did not start; halting\r\n");
        for (;;) {
        }
    }
    rtl_usb_init();
    rtl_tcp_server_start();

    vTaskStartScheduler();
    for (;;) {
    }
}
