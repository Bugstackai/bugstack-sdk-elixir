# Security Policy

## Reporting a Vulnerability

If you discover a security vulnerability, please report it responsibly:

**Email:** security@bugstack.ai

Please do **not** open a public GitHub issue for security vulnerabilities.

We will respond within 48 hours.

## Supported Versions

| Version | Supported |
|---------|-----------|
| 1.x     | Yes       |

## Security Design

- No dependencies: it sends with OTP's own `:httpc`, verifying the server's certificate.
- What is sent: the exception's module, message and stacktrace (each frame with its arity, never its arguments), and for a
  request its route template, method and status. Never the URL, headers,
  cookies, the request body, the client's address or any user data.
- `before_send` lets you change or drop every event before it leaves your app.
- Without an API key nothing is sent.
- The SDK never raises into your application.
- The default endpoint is HTTPS.
