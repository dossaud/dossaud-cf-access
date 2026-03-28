# DosSaud Lab — Cloudflare Access & Gateway Custom Pages

Custom branding for Cloudflare Zero Trust: OTP login, block pages, and login page styling.

## Repository Structure

```
dossaud-cf-access/
├── index.html                  # GitHub Pages landing page (preview all assets)
├── assets/
│   └── logo.svg                # DosSaud Lab shield logo (SVG)
├── pages/
│   ├── block.html              # Gateway block page (URL redirect target)
│   └── access-block.html       # Access custom block page (inline HTML template)
├── scripts/
│   └── setup-cloudflare.sh     # Automated Cloudflare API setup script
└── README.md
```

## What Each File Does

| File | Purpose | Where It's Used |
|------|---------|-----------------|
| `assets/logo.svg` | Brand logo (shield + lock, cyber theme) | Login page logo, Gateway block page logo |
| `pages/block.html` | Gateway block page with policy context | URL redirect target for Gateway DNS/HTTP block policies |
| `pages/access-block.html` | Self-contained HTML block page | Pasted directly into Cloudflare Access > Custom Pages |
| `scripts/setup-cloudflare.sh` | API automation script | Run once to configure everything |

## Quick Start

### 1. Deploy to GitHub Pages

```bash
# Create repo and push
git init
git add .
git commit -m "DosSaud Lab CF Access pages"
git remote add origin git@github.com:YOUR_USERNAME/dossaud-cf-access.git
git push -u origin main
```

In GitHub: **Settings > Pages > Source: Deploy from branch > main > / (root)**

Your pages will be live at: `https://YOUR_USERNAME.github.io/dossaud-cf-access/`

### 2. Create Cloudflare API Token

Go to [Cloudflare Dashboard > My Profile > API Tokens](https://dash.cloudflare.com/profile/api-tokens) and create a token with:

| Permission | Access Level |
|-----------|-------------|
| Access: Organizations, Identity Providers, and Groups | Edit |
| Access: Custom Pages | Edit |
| Zero Trust | Edit |

### 3. Run the Setup Script

```bash
export ACCOUNT_ID="your-cloudflare-account-id"
export CLOUDFLARE_API_TOKEN="your-api-token"
export GITHUB_PAGES_URL="https://YOUR_USERNAME.github.io/dossaud-cf-access"

chmod +x scripts/setup-cloudflare.sh
./scripts/setup-cloudflare.sh
```

The script will:
1. **Enable OTP login** — Creates a One-time PIN identity provider
2. **Create Access block pages** — Uploads the custom HTML for identity and non-identity blocks
3. **Brand the login page** — Sets logo, colors, header/footer text
4. **Configure Gateway block page** — Sets the block page customization with your logo

## Manual Steps (after script)

### Gateway Block Page — URL Redirect

The block page at `pages/block.html` is designed to receive Cloudflare Gateway query parameters via URL redirect. To set it up:

1. Go to **Cloudflare One > Reusable components > Custom pages**
2. Under **Account Gateway block page**, select **Manage**
3. Choose **URL redirect**
4. Enter: `https://YOUR_USERNAME.github.io/dossaud-cf-access/pages/block.html`
5. Enable **Send policy context**
6. **Save**

When Gateway blocks a request, it redirects to your page appending:
```
?cf_user_email=user@example.com&cf_source_ip=1.2.3.4&cf_site_uri=https://blocked.com&cf_rule_id=abc123&cf_filter=http
```

The block page JS parses these and displays them in the info card.

### Enable Block Page per DNS/HTTP Policy

For each Gateway policy you want to show the block page:

1. **Traffic policies > Firewall policies > DNS or HTTP**
2. Edit your Block policy
3. Under **Configure policy settings**, enable **Modify Gateway block behavior**
4. Choose **Use account-level block setting**
5. **Save policy**

### Assign Access Block Pages to Applications

1. Go to **Access > Applications > [Your App]**
2. In application settings, select your custom block page template
3. Assign "DosSaud Lab - Identity Block" for identity failures
4. Assign "DosSaud Lab - Non-Identity Block" for non-identity failures

### Create an OTP Access Policy

To allow users to log in via email OTP:

```bash
# Example: Allow anyone with @dossaud.cc email
curl "https://api.cloudflare.com/client/v4/accounts/$ACCOUNT_ID/access/apps/$APP_ID/policies" \
  --request POST \
  --header "Authorization: Bearer $CLOUDFLARE_API_TOKEN" \
  --json '{
    "name": "Allow DosSaud Lab emails",
    "decision": "allow",
    "include": [
      {
        "email_domain": {
          "domain": "dossaud.cc"
        }
      }
    ]
  }'
```

Or allow specific emails:

```bash
curl "https://api.cloudflare.com/client/v4/accounts/$ACCOUNT_ID/access/apps/$APP_ID/policies" \
  --request POST \
  --header "Authorization: Bearer $CLOUDFLARE_API_TOKEN" \
  --json '{
    "name": "Allow specific users",
    "decision": "allow",
    "include": [
      {
        "email": {
          "email": "saud@dossaud.cc"
        }
      }
    ]
  }'
```

## OTP Login Flow

When a user visits a protected application:

1. Cloudflare shows the branded login page (your logo, dark background)
2. User enters their email address
3. Cloudflare sends a one-time PIN to that email
4. User enters the PIN
5. If the email matches an Access policy → access granted
6. If blocked → your custom block page is shown

## API Reference

All API calls used by the setup script:

| Endpoint | Method | Purpose |
|----------|--------|---------|
| `/accounts/{id}/access/identity_providers` | POST | Create OTP IdP |
| `/accounts/{id}/access/custom_pages` | POST | Create block page templates |
| `/accounts/{id}/access/organizations` | PUT | Set login branding |
| `/accounts/{id}/gateway/configuration` | PATCH | Configure Gateway block page |

## Notes

- The Access custom block page (`access-block.html`) is **self-contained** with inline SVG — no external dependencies. This is required because Cloudflare hosts it directly.
- The Gateway block page (`block.html`) references `../assets/logo.svg` for GitHub Pages, but in production it uses the URL redirect approach where Cloudflare redirects to your GitHub Pages URL.
- Gateway block page URL redirect requires the WARP client or Gateway proxy to be active.
- Custom HTML block pages for Access require **Pay-as-you-go or Enterprise** plan. Free plans can use the default or URL redirect options.
