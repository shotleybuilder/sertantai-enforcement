# Production Environment Variables Checklist

Quick reference for setting up production environment after infrastructure migration.

## ✅ Action Items

### 1. Validate Current Configuration

```bash
mix validate_env
```

### 2. Required Variables (Application Will Fail Without These)

```bash
SECRET_KEY_BASE=____________________  # Generate: mix phx.gen.secret
DATABASE_URL=_______________________
SERTANTAI_AUTH_URL=_________________  # JWKS for the hub's JWT
```

There is no local GitHub login since admin split step 4b (2026-11-29): the
`GITHUB_*` and `TOKEN_SIGNING_SECRET` variables are no longer read. Admin
access comes from the oauth2-proxy gate (split step 8).

### 3. Optional Variables

```bash
PHX_HOST=yourdomain.com  # (defaults to example.com)
PHX_SERVER=true  # (required for production startup)
PORT=4002  # (defaults to 4002)
```

## 🚀 Deployment Steps

1. **Generate the secret locally:**
   ```bash
   mix phx.gen.secret  # For SECRET_KEY_BASE
   ```

2. **Set environment variables in your deployment platform**

3. **Run validation:**
   ```bash
   mix validate_env
   ```

4. **Deploy the logout fix** (already implemented in `lib/ehs_enforcement_web/controllers/auth_controller.ex`)

5. **Test:**
   - Sign in with GitHub ✓
   - Verify admin dashboard appears (if configured as admin) ✓
   - Test logout ✓

## 📚 Full Documentation

See [docs-dev/admin_guides/production_environment_setup.md](docs-dev/admin_guides/production_environment_setup.md) for detailed information.

## 🆘 Need Help?

Run the validation tool with detailed output:
```bash
mix validate_env
```

This will tell you exactly which variables are missing or misconfigured.
