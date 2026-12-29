#ifndef GN_EXPUTT_H
#define GN_EXPUTT_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct GnExPuttSession GnExPuttSession;

/* Returns a JSON string containing discovered IP/firmware, timeout, or error. */
char *gn_exputt_discover(uint32_t timeout_ms);

/* Returns an opaque session; on failure, error_out receives an allocated string. */
GnExPuttSession *gn_exputt_connect(const char *ip_text, uint8_t left_handed, char **error_out);

/* Returns one JSON event, or NULL when no event is currently available. */
char *gn_exputt_poll(GnExPuttSession *session);
uint8_t gn_exputt_find_mat(GnExPuttSession *session, char **error_out);

void gn_exputt_close(GnExPuttSession *session);
void gn_exputt_destroy(GnExPuttSession *session);
void gn_exputt_free_string(char *value);

#ifdef __cplusplus
}
#endif

#endif
