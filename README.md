<!-- AUTO-GENERATED from README.template.md — do not edit directly -->
<!-- generated-by: bun scripts/render-readme.ts · generated-sha256: 34cec2b4ed5286a1f82b2438e94affcc89e026f1432c19e9e4e5181179b44cc5 · two changes that each regenerate this file conflict on this line by design: re-run the command on the merged tree, never pick a side -->
---
doc-type: reference
status: active
owner: jason
updated: 2026-07-28
---

<p align="center">
  <img src="docs/images/dashboard-hero.png" alt="Daily Brief Dashboard" width="800" />
</p>

<h1 align="center">Daily Brief Dashboard</h1>

<p align="center">
  <strong>Customer intelligence that stacks, not data that displays.</strong><br/>
  Walk into every customer conversation prepared — with AI-powered briefs, strategic motions, and 134+ signals per account.
</p>

<p align="center">
  <a href="#quickstart">Quickstart</a> &bull;
  <a href="#features">Features</a> &bull;
  <a href="#intelligence-engine">Intelligence Engine</a> &bull;
  <a href="#screenshots">Screenshots</a> &bull;
  <a href="#setup-wizard">Setup</a> &bull;
  <a href="#architecture">Architecture</a>
</p>

---

## What is this?

A containerized intelligence dashboard for Red Hat Account Solution Architects and Account Executives. One command to install, zero API keys to configure.

It aggregates support cases, subscriptions, cloud spend, pipeline, product intelligence, competitive signals, and Google Workspace data — then layers AI-powered intelligence on top to surface **what matters** and **what to do about it**.

**This is not a data dashboard.** It's an intelligence engine that cross-references 36 modules across 27 data sources, scores every signal for customer relevance, and generates strategic sales plays with evidence-backed recommendations.

```
Your data stays on your machine. Nothing leaves except API calls
to services you already have access to.
```

---

## Quickstart

```bash
mkdir ~/daily-brief && cd ~/daily-brief
curl -fsSL https://github.com/hornjason/daily-brief-dashboard/releases/latest/download/setup.sh | bash
```

That's it. The installer handles prerequisites, pulls the container, and opens the setup wizard. Setup takes ~5 minutes.

**Requirements:** [Podman](https://podman.io/) (or Docker), 4GB RAM, 5GB disk. Linux and macOS on Intel and Apple Silicon.

> Want to inspect the script first? `curl -fsSL https://github.com/hornjason/daily-brief-dashboard/releases/latest/download/setup.sh -o setup.sh` then review it.

### Windows

Two ways in, same result. The installer turns on WSL2, installs Podman, pulls the dashboard and opens the setup wizard. You do not install Podman or WSL yourself.

**Option 1 — download the installer.** Get `setup-amd64.exe` (most PCs) or `setup-arm64.exe` (Snapdragon / ARM PCs) from the [latest release](https://github.com/hornjason/daily-brief-dashboard/releases/latest) and double-click it.

**Option 2 — one command, once the package is listed.** The winget manifest is not yet in the public winget source, so this fails until it is; use Option 1 until then. Open a terminal: press the Windows key, type `Terminal`, press Enter. Paste this and press Enter:

```powershell
winget install HornJason.DailyBriefDashboard
```

Windows asks for permission (a Yes/No prompt). If it says a restart is needed to finish WSL2, restart, then run the installer again (or `winget install` again); it picks up where it stopped. Later, open **Daily Brief Dashboard** from the Start Menu.

---

## Available Pods & Regions

During setup, you select the pods and regions you manage. The shared L3 data source provides nightly-synced subscription, pipeline, and cloud spend data for each pod.

### West Commercial

| Pod | Territory | Status |
|-----|-----------|--------|
| **Northwest** | WEST_COMM_CORP_NORTHWEST | Active |
| **Southwest** | WEST_COMM_CORP_SOUTHWEST | Active |
| **North Central** | WEST_COMM_CORP_NORTH_CENTRAL | Active |
| **South Central** | WEST_COMM_CORP_SOUTH_CENTRAL | Active |

### East Commercial

| Pod | Territory | Status |
|-----|-----------|--------|
| **Rough Riders** | EAST_COMM_CORP_POD01 | Active |
| **Big Apple Ballers** | EAST_COMM_CORP_POD02 | Active |
| **Pythons** | EAST_COMM_CORP_POD03 | Coming Soon |
| **Mad Hatters** | EAST_COMM_CORP_POD05 | Coming Soon |

### Central Enterprise

| Pod | Territory | Status |
|-----|-----------|--------|
| **TOLA** | CENTRAL_ENT_TOLA | Active |
| **High Plains** | CENTRAL_ENT_HIGH_PLAINS | Not a pod — legacy territory prefix inside TOLA; not selectable in setup |

**7 selectable pods** across 3 regions. Each includes SF pipeline reports, territory spreadsheets, and bookings data. During the setup wizard, you select your region and pods — the dashboard automatically imports AEs and customers from the shared data source.

High Plains is reached through territory prefixes (`High_Plains_Terr03`) rather than as a configured pod: it has no entry in `settings.json` and so does not appear in the wizard. ADR-034 says its rows ride in TOLA's combined Salesforce report; where they actually live is still being measured (#1570). A leftover `CENTRAL_ENT_HIGH_PLAINS` CSV in Drive is never read as another pod's substitute: `isOtherPodsFile` in `src/lib/l3-csv-reader.ts` rejects it, provided the other configured pods are passed as siblings.

> Want your region or pod added? Email **maintainer@example.com** with your Salesforce report ID and territory codes.

---

## Features

### Command Center — Your Daily Brief

The main dashboard gives you a morning summary with today's priorities, KPI cards across your portfolio, Red Hat Pulse (news, product releases, upcoming events), and top actions ranked by urgency.

<img src="docs/images/dashboard-hero.png" alt="Command Center Dashboard" width="800" />

### Customer Intelligence — Account Detail (v2.0)

Click any customer to see their full intelligence page — redesigned around intent, not data type. Every section answers "what's the story?" then "what should I do about it?"

- **Account Brief** — AI-generated narrative: who they are, what's happening, what to talk about
- **Sales Strategy** — TDP-aligned expansion phases and tactics with evidence chains, estimated TCV, and one-click campaign generation
- **AI-Discovered Opportunities** — Gemini-surfaced novel sales angles from cross-signal analysis
- **Health Score** — 81-point composite (cases, contacts, renewal, meetings, resolution) with hover breakdown
- **Floating Q&A Widget** — Ask grounded questions about any customer's product data, subscriptions, and tech stack — accessible from any tab
- **3 Sidebar Groups:**
  - **Opportunities** — Product Signals, Expansion Fit, and Recommended Actions (cross-referenced case/solution matches)
  - **People** — Key Contacts with engagement frequency and days-silent alerts
  - **Account Data** — Research Docs, Account Plan, Subscriptions, Cases, Cloud Marketplace, Drive Documents, Signal Sources

<img src="docs/images/customer-intelligence.png" alt="Customer Intelligence View" width="800" />

### Sales Strategy — AI-Powered Sales Plays

The intelligence engine cross-references your customer's tech stack, support cases, subscriptions, cloud spend, and pipeline to generate strategic sales plays. Each motion has phases with evidence-backed tactics, compressed views that expand on click, and estimated TCV.

<img src="docs/images/strategic-motion.png" alt="Strategic Motion with Evidence" width="800" />

### Pipeline & Cloud Spend

Full pipeline visualization with ACV breakdowns by forecast stage, owner, and top opportunities. Cloud spend (CCSP) tracking by partner, with account-level trends.

<img src="docs/images/pipeline-view.png" alt="Pipeline and Cloud Spend" width="800" />

### Product Intelligence

Track new product releases, tech previews, and GA announcements across the Red Hat portfolio. Filter by product family, lifecycle stage, or feature set. Spotlight cards highlight what's new and relevant to your customers.

<img src="docs/images/products-page.png" alt="Product Intelligence" width="800" />

### AI-Generated Campaigns

Generate personalized outreach campaigns per customer, with style guides matching your AE's voice, value propositions mapped to the customer's business objectives, and role-specific email templates.

<img src="docs/images/campaigns.png" alt="AI Campaigns" width="800" />

### Meeting Prep

Pre-meeting intelligence briefs with full customer context, talking points, and recent activity — exported directly to Google Docs with Red Hat brand formatting.

### Red Hat Events

Browse upcoming Red Hat events filtered by format (in-person, virtual, hybrid), product focus (AAP, OCP, RHEL, RHOAI), and region. Share event links directly with customers.

<img src="docs/images/events-page.png" alt="Events Page" width="800" />

### Book of Business

Portfolio triage view with filterable account lists, summary totals, and combined filter states across AEs and products.

<img src="docs/images/book-of-business.png" alt="Book of Business" width="800" />

---

## Intelligence Engine

This dashboard is built on a **graph-based intelligence engine** — not a simple data aggregator. Raw data from 36 modules flows through a three-layer architecture that scores, routes, and synthesizes signals into actionable intelligence.

### How It Works

```mermaid
flowchart TD
    subgraph Sources["DATA SOURCES (36 Modules)"]
        S1[Support Cases]
        S2[Subscriptions]
        S3[Cloud Spend]
        S4[Pipeline]
        S5[Tech Stack Detection]
        S6[News Radar]
        S7[Competitive Intel]
        S8[Product Lifecycle]
        S9[Ecosystem Catalog]
        S10[Solution Plays]
        S11["+ 26 more..."]
    end

    subgraph Layer1["LAYER 1: Signal Production"]
        direction LR
        L1[Each module produces signals<br/>with structured metadata:<br/>rawRelevance, products, severity,<br/>confidence, customer context]
    end

    subgraph Layer2["LAYER 2: Scoring Engine"]
        direction LR
        L2A[Specificity Detection<br/>Customer · Industry · General]
        L2B[Score Boosters<br/>+revenue +severity +renewal<br/>+products +confidence]
        L2C[Time Decay &<br/>Budget Caps]
    end

    subgraph Layer3["LAYER 3: Template Engine"]
        direction LR
        L3A[Signal Routing<br/>metadata → section]
        L3B[10 Deterministic<br/>Template Sections]
        L3C[Gemini Synthesis<br/>narrative only]
    end

    subgraph Consumers["CONSUMERS"]
        C1[Account Briefs]
        C2[Strategic Motions]
        C3[Campaign Generator]
        C4[Meeting Prep]
        C5[Playbooks]
    end

    Sources --> Layer1
    Layer1 --> Layer2
    Layer2 --> Layer3
    Layer3 --> Consumers

    style Sources fill:#1a2332,stroke:#00bcd4,color:#e0e0e0
    style Layer1 fill:#1a2332,stroke:#ff9800,color:#e0e0e0
    style Layer2 fill:#1a2332,stroke:#4caf50,color:#e0e0e0
    style Layer3 fill:#1a2332,stroke:#9c27b0,color:#e0e0e0
    style Consumers fill:#1a2332,stroke:#f44336,color:#e0e0e0
```

### The Three Layers

**Layer 1 — Signal Production** &nbsp; Each of 36 modules produces signals with structured metadata. A module reports facts — it never decides importance. Signals carry `rawRelevance`, `redHatProducts`, `severity`, `confidence`, `customerSlug`, and more.

**Layer 2 — Centralized Scoring** &nbsp; A single scoring engine evaluates every signal. It detects specificity (is this customer-specific, industry-level, or general?), applies boosters (revenue, severity, renewal urgency, product match), and enforces budget caps per source so no one data stream dominates.

**Layer 3 — Template Engine** &nbsp; Scored signals are routed to deterministic template sections based on metadata — not editorial judgment. 10 of 18 output sections are fully deterministic (no AI). Gemini only writes narrative synthesis; it never decides what signals matter or where they appear.

### Signal Scoring

Every signal is scored 0–100 using specificity detection and contextual boosters:

| Tier | Score | Meaning | Example |
|------|-------|---------|---------|
| **Critical** | 90–100 | Revenue impact, urgent action | Sev1 case on evaluating tech |
| **High** | 70–89 | Directly actionable | Customer tech + RH product mapping |
| **Medium** | 50–69 | Useful context | Subscription renewal data |
| **Low** | 35–49 | Background awareness | Industry trend, low confidence |
| **Noise** | 0–34 | Filtered from output | Generic blog post |

A generic "OpenShift 4.22 released" signal scores 15 (noise). The **same signal** scores 85 (high) when the customer has OpenShift subscriptions expiring in 30 days with active support cases — because the scoring engine cross-references metadata across all signal sources.

### The Intelligence Graph

The intelligence graph is a **strategic cross-reference matrix** that connects signals across modules:

```mermaid
flowchart LR
    subgraph Cross["CROSS-REFERENCE MATRIX"]
        TS[Tech Stack] -->|"detected ServiceNow"| SP[Solution Plays]
        SP -->|"automation play"| SM[Strategic Motion]
        
        SUB[Subscriptions] -->|"expiring 30d"| SM
        CASES[Support Cases] -->|"Sev1 on AAP"| SM
        
        CCSP[Cloud Spend] -->|"$160K AWS"| MKT[Marketplace]
        MKT -->|"CPPO eligible"| SM
        
        PIPE[Pipeline] -->|"$500K opp"| SM
        
        SM -->|"3 phases, 17 TDPs"| OUT["Strategic Motion Output:<br/>Anchor · Expand · Transform<br/>Est. TCV: $507K"]
    end

    style Cross fill:#1a2332,stroke:#00bcd4,color:#e0e0e0
    style SM fill:#2a3a4a,stroke:#ff9800,color:#e0e0e0
    style OUT fill:#2a3a4a,stroke:#4caf50,color:#e0e0e0
```

The result: instead of showing you 134 disconnected data points, the dashboard surfaces **"Build and Run Applications for Crowdstrike — 3 phases, 17 TDPs, Est. TCV $507K, high confidence"** with evidence trails linking back to specific cases, subscriptions, and marketplace opportunities.

### What Makes This Different

| Traditional Dashboard | Daily Brief Intelligence |
|---|---|
| Shows raw data | Cross-references 36 modules into scored insights |
| Static views | Dynamic scoring — same data, different score per customer |
| Manual analysis | Auto-generated strategic motions with evidence |
| Flat data display | Graph-based intelligence that stacks and compounds |
| Generic recommendations | Customer-specific plays with TCV estimates |
| Requires interpretation | Surfaces "what to do" not just "what happened" |

<img src="docs/images/intelligence-graph.png" alt="Intelligence Graph Admin" width="600" />

---

## Screenshots

<details>
<summary><strong>Click to expand full screenshot gallery</strong></summary>

| View | Description |
|------|-------------|
| <img src="docs/images/dashboard-hero.png" width="400" /> | **Command Center** — Morning summary, KPIs, Red Hat Pulse, top actions, pipeline overview |
| <img src="docs/images/customer-intelligence.png" width="400" /> | **Customer Detail** — Health score, sales strategy, signals, account brief, floating Q&A |
| <img src="docs/images/strategic-motion.png" width="400" /> | **Sales Strategy** — Evidence-backed phases with tactics and recommendations |
| <img src="docs/images/pipeline-view.png" width="400" /> | **Pipeline** — ACV by stage, owner breakdown, top opportunities |
| <img src="docs/images/products-page.png" width="400" /> | **Products** — Release radar, tech previews, product spotlight |
| <img src="docs/images/campaigns.png" width="400" /> | **Campaigns** — AI-generated outreach with AE voice matching |
| <img src="docs/images/events-page.png" width="400" /> | **Events** — Filterable by format, product, and region |
| <img src="docs/images/book-of-business.png" width="400" /> | **Book of Business** — Portfolio triage with combined filters |

</details>

---

## Setup Wizard

After the installer finishes, the setup wizard opens in your browser at `http://localhost:7777/dashboard/setup`:

### Step 1 — Google Auth

Click **Connect Google** to authorize Gmail, Calendar, Drive, and Sheets. Uses a shared GCP project — any `@redhat.com` Google Workspace account works automatically. OAuth keys are bundled with the container.

### Step 2 — AEs & Customers

1. Paste your **AE parent folder URL** (a Google Drive folder you create)
2. Click **Add AE** for each AE you manage
3. Bootstrap runs automatically — creates Drive folder structure, imports customer data from the shared L3 data source

### Step 3 — AI Settings (Optional)

Configure AI brief generation preferences. Briefs work out of the box using your Google OAuth token with Vertex AI — no additional API keys needed. Choosing Claude instead needs an Anthropic API key (`ANTHROPIC_API_KEY`) or Claude on Vertex (`CLAUDE_VERTEX_PROJECT`); a Claude subscription (Pro or Max, or the `claude` CLI login) is not a backend the dashboard can use.

Then click **Open Dashboard** at `http://localhost:7777/dashboard`. First data sync takes 3–5 minutes.

> **Google OAuth error?** The shared GCP project uses Internal consent mode — any `@redhat.com` account can authorize. Email **maintainer@example.com** if you hit issues.

---

## What is the AE Parent Folder?

A Google Drive folder you create that becomes the root of your data structure:

```
Your AE Parent Folder/
  ├── {AE Name}/
  │   ├── SF Bookings.gsheet       ← subscription data
  │   ├── CCSP.gsheet              ← cloud spend
  │   ├── Pipeline.gsheet          ← Salesforce pipeline
  │   └── {Customer Name}/         ← per-customer docs & intelligence
  ├── Config/                      ← backup sheets
  └── Products/                    ← product intel (openshift, rhel, ansible...)
```

Bootstrap populates everything from the shared L3 data source (updated nightly). The folder lives in your personal Drive — nothing is shared unless you share it.

---

## Data Sources

| Source | What it provides | Update frequency |
|--------|-----------------|------------------|
| **Red Hat Customer Portal** | Support cases by severity | Scheduled + on-demand |
| **Salesforce Bookings** | Subscriptions, renewals, ACV | Nightly via L3 |
| **Salesforce Pipeline** | Opportunities by stage and owner | Nightly via L3 |
| **CCSP (Cloud Spend)** | Cloud consumption by partner | Nightly via L3 |
| **Google Gmail** | Email context for meeting prep | On-demand |
| **Google Calendar** | Upcoming meetings and attendees | On-demand |
| **Red Hat Product Lifecycle** | Release radar, GA/TP/EOL dates | Scheduled |
| **Red Hat Events** | Upcoming events by region/product | Scheduled |
| **Red Hat RSS** | News, blog posts, announcements | Scheduled |
| **SalesHub** | Sales plays, TDPs, solution kits | Scheduled |
| **Cloud Marketplace** | AWS/Azure/GCP offers, CPPO eligibility | Scheduled |
| **Ecosystem Catalog** | Partner integrations, certifications | Scheduled |
| **Tech Stack Detection** | Customer infrastructure signals | On intelligence generation |
| **Competitive Intel** | M&A activity, competitive positioning | Scheduled |
| **News Radar** | Customer-specific news monitoring | Scheduled |
| **Vertex AI (Gemini)** | Account briefs, narrative synthesis | On-demand (4h cache) |

All data is cached locally. The dashboard runs entirely on your machine.

---

## Stopping and Restarting

```bash
podman stop pai-dashboard     # stop
podman start pai-dashboard    # restart
podman rm pai-dashboard       # remove (data preserved in ./data/)
```

## Upgrading

### One-command upgrade (recommended)

```bash
curl -sfL https://github.com/hornjason/daily-brief-dashboard/releases/latest/download/upgrade.sh | bash
```

This automatically stops and removes the old container, pulls the latest release, starts the new container, and verifies the dashboard is healthy. All data in `~/daily-brief/data/` is preserved. No manual `podman stop` or `podman rm` needed. Takes ~30 seconds.

Preview what it'll do first:

```bash
curl -sfL https://github.com/hornjason/daily-brief-dashboard/releases/latest/download/upgrade.sh | bash -s -- --dry-run
```

Upgrade to a specific version:

```bash
curl -sfL https://github.com/hornjason/daily-brief-dashboard/releases/latest/download/upgrade.sh | bash -s -- --version=v1.7.3
```

### Manual upgrade

If you prefer to run the commands yourself:

```bash
cd ~/daily-brief

# 1. Check your current version
podman exec pai-dashboard cat /app/package.json | grep version

# 2. Pull the latest image
podman pull ghcr.io/hornjason/daily-brief-dashboard:latest

# 3. Stop and remove the old container (data is safe — it's on the host)
podman stop pai-dashboard
podman rm pai-dashboard

# 4. Start the new container
podman run -d \
  --name pai-dashboard \
  --restart unless-stopped \
  -p 127.0.0.1:7777:7777 \
  -p 127.0.0.1:6080:6080 \
  -v ./data:/data \
  -e PORT=7777 \
  -e CONFIG_DIR=/data/config \
  -e CACHE_DIR=/data/cache \
  -e RH_PROFILE_DIR=/data/rh-profile \
  -e UNIFIED_INTELLIGENCE=true \
  --env-file .env \
  --shm-size 2g \
  --memory 8g \
  ghcr.io/hornjason/daily-brief-dashboard:latest

# 5. Verify it's running
curl -sf http://localhost:7777/api/admin/health && echo "✔ healthy"
```

> **Linux note:** Add `:z` to the volume mount: `-v ./data:/data:z`

Data and configuration are preserved across upgrades — only the application code changes.

---

## Troubleshooting

| Problem | Solution |
|---------|----------|
| Podman machine not running (macOS) | `podman machine start` |
| RAM too low | `podman machine stop && podman machine set --memory 4096 && podman machine start` |
| Container exits immediately | `podman logs pai-dashboard` |
| Dashboard not loading | `podman ps` to verify container is running |
| Google auth errors | Re-run setup wizard at `/dashboard/setup` |
| AI briefs empty | Check `podman logs pai-dashboard` — uses your Google OAuth token |
| SELinux errors | Use `:Z` volume suffix (Podman on RHEL/Fedora) |
| Port 7777 in use | Set `PORT=7778` in `.env` and re-run `setup.sh` |
| VNC port 6080 in use (e.g. a second install on the same machine) | Re-run with a free port: `VNC_PORT=6090 ./setup.sh` |

Still stuck? Email **maintainer@example.com**.

---

## Advanced Install

<details>
<summary><strong>Manual container setup (without installer script)</strong></summary>

### 1. Pull the image

```bash
mkdir ~/daily-brief && cd ~/daily-brief
podman pull ghcr.io/hornjason/daily-brief-dashboard:latest
```

### 2. Create data directories

```bash
mkdir -p ./data/config ./data/cache ./data/rh-profile
```

### 3. Create `.env`

```bash
cat > .env << 'EOF'
PORT=7777
# VERTEX_PROJECT_ID=your-vertex-project
# GEMINI_MODEL=gemini-2.5-flash
EOF
```

### 4. Run

```bash
podman run -d \
  --name pai-dashboard \
  --restart unless-stopped \
  -p 127.0.0.1:7777:7777 \
  -v ./data:/data:Z \
  --env-file .env \
  -e PORT=7777 \
  -e CONFIG_DIR=/data/config \
  -e CACHE_DIR=/data/cache \
  -e RH_PROFILE_DIR=/data/rh-profile \
  --shm-size 2g \
  ghcr.io/hornjason/daily-brief-dashboard:latest
```

> **Docker users:** Replace `podman` with `docker` and remove the `:Z` volume suffix.

### Memory

The container needs at least **4 GB of memory** available to the podman machine. If you see OOM kills or slow Gemini calls:

```bash
# Check current podman machine memory
podman machine inspect --format '{{.Resources.Memory}}'

# Increase (requires restart — stops all containers)
podman machine stop
podman machine set --memory 8192
podman machine start
```

To set a container-level memory limit, add `--memory 4g` to the `podman run` command. You cannot change memory on a running container — stop, remove, and re-run with the new flag.

Open the setup wizard at `http://localhost:7777/dashboard/setup`.

### Environment Variables

| Variable | Default | Description |
|---|---|---|
| `VERTEX_PROJECT_ID` | none (set it in `.env`) | The one setting that names the GCP project for every Vertex AI call; `GOOGLE_CLOUD_PROJECT` is a legacy alias. A fresh install that sets neither gets a named error; `scripts/setup.sh` writes it into an existing `.env` once on upgrade |
| `GOOGLE_CLOUD_LOCATION` | `us-east1` | Vertex AI region |
| `GEMINI_MODEL` | `gemini-2.5-flash` | Model for brief generation |
| `ANTHROPIC_API_KEY` | none | An Anthropic API key makes Claude choosable in Admin. A Claude subscription (Pro or Max, or the `claude` CLI login) is not a backend and does not count |
| `CLAUDE_VERTEX_PROJECT` | none | Claude on Vertex AI (authenticates with Google application default credentials) makes Claude choosable in Admin; set either this or `ANTHROPIC_API_KEY` |
| `PORT` | `7777` | Server port |

</details>

---

## Architecture

The dashboard is built with React + TypeScript on the frontend and Bun + TypeScript on the backend. 36 feature modules register with a central registry. The intelligence engine scores and routes signals deterministically. Gemini handles narrative synthesis only — all signal ranking, filtering, and routing is code, not prompts.

**Supported platforms:** Linux and macOS on Intel (x86_64) and Apple Silicon (arm64). Multi-arch container image.

**System requirements:** 4GB RAM minimum (8GB recommended), 5GB disk, 2+ cores.

### Signal Pipeline

How raw data becomes actionable intelligence — end to end:

```mermaid
flowchart TD
    subgraph Bootstrap["BOOTSTRAP"]
        B1[Drive Folder Structure]
        B2[Salesforce Bookings Import]
        B3[Customer Discovery]
    end

    subgraph Intel["INTELLIGENCE GENERATION"]
        IG1["Gemini + Google Search Grounding"]
        IG2[Company Intelligence Doc]
        IG3[Industry Analysis Doc]
        IG1 --> IG2
        IG1 --> IG3
    end

    subgraph Signals["SIGNAL PIPELINE (main signals)"]
        direction LR
        SIG1["Support Cases"]
        SIG2["Subscriptions"]
        SIG3["Cloud Spend"]
        SIG4["Pipeline"]
        SIG5["Emails"]
        SIG6["Meetings"]
        SIG7["Drive Docs"]
    end

    subgraph Scoring["CROSS-REFERENCE ENGINE"]
        CR1["Specificity Detection\n(customer · industry · general)"]
        CR2["Confidence Scoring\n(revenue · severity · renewal · products)"]
        CR3["Budget Caps & Time Decay"]
        CR1 --> CR2 --> CR3
    end

    subgraph Gate["QUALITY GATE"]
        QG["11-Check Validator\nsignal completeness · freshness\ncross-source consistency"]
    end

    subgraph Output["THE BRIEF"]
        OUT1["Morning Summary"]
        OUT2["Account Briefs"]
        OUT3["Strategic Motions"]
        OUT4["Campaign Generator"]
        OUT5["Account Plans"]
    end

    Bootstrap --> Intel
    Intel --> Signals
    Signals --> Scoring
    Scoring --> Gate
    Gate --> Output

    style Bootstrap fill:#1a2332,stroke:#00bcd4,color:#e0e0e0
    style Intel fill:#1a2332,stroke:#ff9800,color:#e0e0e0
    style Signals fill:#1a2332,stroke:#2196f3,color:#e0e0e0
    style Scoring fill:#1a2332,stroke:#4caf50,color:#e0e0e0
    style Gate fill:#1a2332,stroke:#ff5722,color:#e0e0e0
    style Output fill:#1a2332,stroke:#9c27b0,color:#e0e0e0
```

**Day 1:** Bootstrap imports your customers and generates intelligence docs. **Day 30:** Seven signal sources are accumulating context. **Day 90:** The cross-reference engine knows your customer — briefs surface patterns you haven't noticed yet.

---

## AI Challenge Themes

Three themes guide where the team focuses improvements. Each maps to a specific stage in the pipeline above.

### Theme A: "Show Your Work"

Make the intelligence pipeline transparent. Users should see *why* the platform recommends what it recommends.

| Improvement Area | Pipeline Stage | Example |
|---|---|---|
| Signal provenance trails | Cross-Reference Engine | "This recommendation comes from 3 cases + 1 renewal + marketplace data" |
| Quality score visibility | Quality Gate | Show the 11-check validator score on each brief section |
| Data maturity indicators | Signal Pipeline | "Cloud spend: 90 days of history" vs "Cloud spend: first sync today" |
| Account plan showcase | The Brief | Structured output with evidence chains visible |

**Judging criteria:** Innovation, Technical Excellence, User Experience

### Theme B: "Make It Smarter"

Improve the recommendations themselves — better signals, better reasoning, better timing.

| Improvement Area | Pipeline Stage | Example |
|---|---|---|
| "Why now" reasoning | Cross-Reference Engine | "Renewal in 45 days + open Sev1 = risk. Act before renewal conversation" |
| Signal chain visualization | Scoring Engine | Show which signals combined to produce a strategic motion |
| Trend indicators | Signal Pipeline | "Support cases trending up 3x over 60 days" |
| Delta tracking | The Brief | "Since your last brief: 2 new cases, pipeline moved from Stage 3 to 4" |

**Judging criteria:** Innovation, Technical Excellence

### Theme C: "Make It Shine"

Polish the experience — make it intuitive for someone who's never seen it before.

| Improvement Area | Pipeline Stage | Example |
|---|---|---|
| Morning Summary hierarchy | The Brief | Visual priority ranking — critical actions above context |
| Loading states | All stages | Skeleton screens instead of spinners during signal ingestion |
| First-time user experience | Bootstrap | Guided walkthrough from install to first brief |
| Navigation cleanup | The Brief | Active sidebar states, remove dead tabs |

**Judging criteria:** User Experience, Feasibility

---

## Who Uses This

The platform serves different roles differently. Here's what each person sees:

**Account Solution Architect** — Your daily operating system. Morning summary tells you which customer needs attention *today*. Account briefs give you the full story before every call. Strategic motions show you the play, the evidence, and the estimated TCV — so you walk in with a plan, not a question.

**Ansible Evangelist** — Filter by AAP across the entire portfolio. See which customers have Ansible subscriptions expiring, which ones opened automation-related cases, and where the product intelligence radar spotted a new AAP feature that maps to a customer's tech stack. Turn product knowledge into customer-specific talking points.

**Fleet Console Manager** — Portfolio-level triage across hundreds of accounts. The Book of Business view shows health scores, case trends, and renewal urgency at a glance. Morning synthesis highlights cross-customer patterns — "3 accounts in manufacturing sector all opened storage-related cases this week" — that individual ASAs might miss.

**Performance & Scale Engineers** — The signal pipeline processes thousands of data points per sync cycle. Latency budgets enforce sub-200ms API responses. The scoring engine evaluates every signal in real time. For engineers interested in AI pipeline architecture: the three-layer design (signal production, centralized scoring, template routing) is documented in ARCHITECTURE.md with full data flow diagrams.

**Ecosystem Marketing** — Track which Red Hat partner integrations and certifications matter to real customers. The ecosystem catalog and marketplace modules surface AWS/Azure/GCP offers, CPPO eligibility, and partner certification status — mapped to actual customer cloud spend data. Campaign generation produces role-specific outreach with value propositions tied to the customer's business context.

---

<p align="center">
  <em>Built for Red Hat Account Solution Architects.</em><br/>
  <strong>maintainer@example.com</strong>
</p>
