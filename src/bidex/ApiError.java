package bidex;

/** An error that becomes an HTTP status plus {"detail": "..."}, which the frontend already displays. */
final class ApiError extends RuntimeException {
    final int status;                              // HTTP status code

    ApiError(int status, String detail) {
        super(detail);                             // message shown to the user
        this.status = status;
    }
}
