/*
 * LLM-MD Goblins FFI Interface
 * C wrapper for Guile Goblins to enable Racket integration
 * 
 * This header defines the C API for accessing Guile Goblins functionality
 * from Racket via FFI. The implementation would bridge to the actual
 * Guile Goblins library.
 */

#ifndef GOBLINS_FFI_H
#define GOBLINS_FFI_H

#include <stddef.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Opaque types for Goblins objects */
typedef struct goblins_vat goblins_vat_t;
typedef struct goblins_actor goblins_actor_t;
typedef struct goblins_promise goblins_promise_t;

/* Error codes */
typedef enum {
    GOBLINS_SUCCESS = 0,
    GOBLINS_ERROR_INVALID_PARAM = -1,
    GOBLINS_ERROR_VAT_CREATION_FAILED = -2,
    GOBLINS_ERROR_ACTOR_CREATION_FAILED = -3,
    GOBLINS_ERROR_TRANSPORT_NOT_AVAILABLE = -4,
    GOBLINS_ERROR_CONNECTION_FAILED = -5,
    GOBLINS_ERROR_MESSAGE_SEND_FAILED = -6,
    GOBLINS_ERROR_OUT_OF_MEMORY = -7,
    GOBLINS_ERROR_INVALID_OCAP_URI = -8
} goblins_error_t;

/* Transport types */
typedef enum {
    GOBLINS_TRANSPORT_TCP = 0,
    GOBLINS_TRANSPORT_TOR = 1,
    GOBLINS_TRANSPORT_WEBSOCKET = 2,
    GOBLINS_TRANSPORT_UNIX = 3,
    GOBLINS_TRANSPORT_QUIC = 4
} goblins_transport_type_t;

/* Vat management */

/**
 * Create a new Goblins vat with specified transport configuration
 * @param vat_id Unique identifier for the vat
 * @param transport_type Type of transport to use
 * @param config_json JSON string containing transport-specific configuration
 * @return Pointer to created vat, or NULL on failure
 */
goblins_vat_t* goblins_vat_create(const char* vat_id, 
                                  goblins_transport_type_t transport_type,
                                  const char* config_json);

/**
 * Create a vat with multiple transport endpoints
 * @param vat_id Unique identifier for the vat  
 * @param transport_configs Array of JSON configuration strings
 * @param transport_count Number of transport configurations
 * @return Pointer to created vat, or NULL on failure
 */
goblins_vat_t* goblins_vat_create_multi_transport(const char* vat_id,
                                                   const char** transport_configs,
                                                   size_t transport_count);

/**
 * Destroy a vat and clean up all associated resources
 * @param vat Pointer to vat to destroy
 * @return Error code
 */
goblins_error_t goblins_vat_destroy(goblins_vat_t* vat);

/**
 * Check if a vat is currently running
 * @param vat Pointer to vat to check
 * @return true if running, false otherwise
 */
bool goblins_vat_is_running(goblins_vat_t* vat);

/**
 * Get the network URI for a vat (for connection purposes)
 * @param vat Pointer to vat
 * @return Newly allocated string containing URI, caller must free()
 */
char* goblins_vat_get_uri(goblins_vat_t* vat);

/**
 * Get information about a vat's configuration and status
 * @param vat Pointer to vat
 * @return Newly allocated JSON string with vat info, caller must free()
 */
char* goblins_vat_get_info(goblins_vat_t* vat);

/* Actor management */

/**
 * Create a new actor within a vat
 * @param vat Pointer to vat that will host the actor
 * @param actor_id Unique identifier for the actor within the vat
 * @param behavior_context JSON string defining actor behavior and initial state
 * @return Pointer to created actor, or NULL on failure
 */
goblins_actor_t* goblins_actor_create(goblins_vat_t* vat,
                                      const char* actor_id,
                                      const char* behavior_context);

/**
 * Get the object capability URI for an actor
 * @param actor Pointer to actor
 * @return Newly allocated string containing ocap URI, caller must free()
 */
char* goblins_actor_get_ocap_uri(goblins_actor_t* actor);

/**
 * Send a synchronous message to an actor
 * @param actor Pointer to target actor
 * @param message_json JSON string containing message data
 * @return Newly allocated JSON string with response, caller must free()
 */
char* goblins_actor_send_message_sync(goblins_actor_t* actor,
                                      const char* message_json);

/**
 * Send an asynchronous message to an actor
 * @param actor Pointer to target actor
 * @param message_json JSON string containing message data
 * @return Promise object for eventual response, or NULL on failure
 */
goblins_promise_t* goblins_actor_send_message_async(goblins_actor_t* actor,
                                                    const char* message_json);

/* Remote connections */

/**
 * Connect to a remote actor using its ocap URI
 * @param local_vat Local vat to use for connection
 * @param ocap_uri Object capability URI of remote actor
 * @return Pointer to remote actor reference, or NULL on failure
 */
goblins_actor_t* goblins_connect_to_actor(goblins_vat_t* local_vat,
                                          const char* ocap_uri);

/**
 * Connect to a remote actor with timeout
 * @param local_vat Local vat to use for connection
 * @param ocap_uri Object capability URI of remote actor
 * @param timeout_ms Connection timeout in milliseconds
 * @return Pointer to remote actor reference, or NULL on failure
 */
goblins_actor_t* goblins_connect_to_actor_timeout(goblins_vat_t* local_vat,
                                                  const char* ocap_uri,
                                                  int timeout_ms);

/* Promise handling */

/**
 * Check if a promise has been resolved
 * @param promise Pointer to promise
 * @return true if resolved, false if still pending
 */
bool goblins_promise_is_resolved(goblins_promise_t* promise);

/**
 * Get the result of a resolved promise
 * @param promise Pointer to resolved promise
 * @return Newly allocated JSON string with result, caller must free()
 */
char* goblins_promise_get_result(goblins_promise_t* promise);

/**
 * Wait for a promise to resolve with timeout
 * @param promise Pointer to promise
 * @param timeout_ms Timeout in milliseconds, -1 for infinite
 * @return Error code (GOBLINS_SUCCESS if resolved within timeout)
 */
goblins_error_t goblins_promise_wait(goblins_promise_t* promise, int timeout_ms);

/**
 * Destroy a promise and free associated resources
 * @param promise Pointer to promise to destroy
 */
void goblins_promise_destroy(goblins_promise_t* promise);

/* Transport information and management */

/**
 * Get list of available transport types
 * @param count Pointer to store number of transports
 * @return Array of transport type enums, caller must free()
 */
goblins_transport_type_t* goblins_list_transports(size_t* count);

/**
 * Check if a specific transport type is available
 * @param transport_type Transport type to check
 * @return true if available, false otherwise
 */
bool goblins_transport_available(goblins_transport_type_t transport_type);

/**
 * Get information about a transport type
 * @param transport_type Transport type to query
 * @return Newly allocated JSON string with transport info, caller must free()
 */
char* goblins_transport_get_info(goblins_transport_type_t transport_type);

/**
 * Test connectivity for a transport configuration
 * @param transport_type Transport type to test
 * @param config_json JSON configuration for the transport
 * @return Error code indicating test result
 */
goblins_error_t goblins_transport_test(goblins_transport_type_t transport_type,
                                       const char* config_json);

/* Utility functions */

/**
 * Get the last error message (thread-local)
 * @return String describing the last error, do not free()
 */
const char* goblins_get_last_error(void);

/**
 * Set log level for Goblins library
 * @param level Log level (0=error, 1=warn, 2=info, 3=debug)
 */
void goblins_set_log_level(int level);

/**
 * Initialize the Goblins library (call once at startup)
 * @return Error code
 */
goblins_error_t goblins_init(void);

/**
 * Cleanup the Goblins library (call once at shutdown)  
 */
void goblins_cleanup(void);

/**
 * Free a string allocated by the Goblins library
 * @param str String to free
 */
void goblins_free_string(char* str);

/* Configuration helpers */

/**
 * Create TCP transport configuration JSON
 * @param host Host to bind/connect to
 * @param port Port number
 * @param use_tls Whether to use TLS encryption
 * @return Newly allocated JSON string, caller must free()
 */
char* goblins_config_tcp(const char* host, int port, bool use_tls);

/**
 * Create Tor transport configuration JSON
 * @param control_port Tor control port
 * @param service_name Service name for hidden service
 * @param auth_cookie Path to Tor auth cookie file (optional)
 * @return Newly allocated JSON string, caller must free()
 */
char* goblins_config_tor(int control_port, const char* service_name, 
                         const char* auth_cookie);

/**
 * Create WebSocket transport configuration JSON
 * @param host Host to bind/connect to
 * @param port Port number  
 * @param path WebSocket path
 * @param use_ssl Whether to use WSS
 * @return Newly allocated JSON string, caller must free()
 */
char* goblins_config_websocket(const char* host, int port, 
                               const char* path, bool use_ssl);

/**
 * Create Unix socket transport configuration JSON
 * @param socket_path Path to Unix socket file
 * @param permissions File permissions in octal (e.g., 0600)
 * @return Newly allocated JSON string, caller must free()
 */
char* goblins_config_unix(const char* socket_path, int permissions);

#ifdef __cplusplus
}
#endif

#endif /* GOBLINS_FFI_H */
