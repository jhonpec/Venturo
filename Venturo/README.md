# Venturo Smart Contract

A decentralized crowdfunding platform built on the Stacks blockchain for pooling investments in startup ventures. VenturePool enables entrepreneurs to raise capital through tokenized investments while providing investors with a transparent and secure way to back early-stage companies.

## Overview

Venturo is a smart contract written in Clarity that facilitates venture capital crowdfunding with built-in escrow functionality, automated commission distribution, and refund mechanisms for failed campaigns.

## Features

### Core Functionality
- **Launch Ventures**: Entrepreneurs can create funding campaigns with customizable goals and deadlines
- **Investment Pooling**: Investors can contribute STX tokens to ventures they believe in
- **Automated Escrow**: Funds are held securely in the contract until funding goals are met
- **Commission System**: Platform takes a configurable commission (default 2.5%) on successful campaigns
- **Refund Mechanism**: Automatic refunds for investors if ventures fail to reach their goals
- **Time-based Campaigns**: Ventures have deadlines enforced at the blockchain level

### Security Features
- Access control for founders and platform administrators
- Investment tracking per investor
- Duplicate investment prevention through aggregation
- Emergency halt functionality for platform admin

## Contract Architecture

### Constants

```clarity
platform-admin: The deployer of the contract (platform owner)
commission-rate: 250 basis points (2.5%)
```

### Error Codes

| Code | Error | Description |
|------|-------|-------------|
| u100 | err-admin-required | Action requires admin privileges |
| u101 | err-venture-missing | Venture ID does not exist |
| u102 | err-access-denied | Caller lacks permission |
| u103 | err-invalid-value | Invalid parameter value |
| u104 | err-venture-inactive | Venture is not active |
| u105 | err-goal-not-met | Funding goal not reached |
| u106 | err-duplicate-investment | Reserved for future use |
| u107 | err-funds-unavailable | Insufficient contract balance |
| u108 | err-time-expired | Campaign deadline passed |
| u109 | err-time-remaining | Campaign still active |
| u110 | err-invalid-timeframe | Invalid close date |

### Data Structures

#### Ventures Map
Stores venture campaign details:
- `founder`: Principal who created the venture
- `venture-name`: Name of the venture (max 100 chars)
- `pitch`: Description/pitch (max 500 chars)
- `funding-goal`: Target amount in microSTX
- `raised-amount`: Current amount raised
- `close-date`: Block height deadline
- `active-status`: Whether venture is accepting investments
- `fully-funded`: Whether goal was reached and funds distributed
- `recipient`: Address to receive funds upon success

#### Investments Map
Tracks individual investment transactions:
- Key: `{venture-id, investor}`
- Value: `{invested amount, block-height}`

#### Investor Totals Map
Aggregates total investment per investor per venture:
- Key: `{venture-id, investor}`
- Value: Total amount invested

#### Venture Investors Map
Lists all unique investors for each venture (max 100 investors per venture)

## Public Functions

### For Entrepreneurs

#### `launch-venture`
Create a new venture funding campaign.

```clarity
(launch-venture 
  (venture-name (string-ascii 100))
  (pitch (string-ascii 500))
  (funding-goal uint)
  (close-date uint)
  (recipient principal))
```

**Parameters:**
- `venture-name`: Name of your venture
- `pitch`: Brief description of your business
- `funding-goal`: Target amount in microSTX (1 STX = 1,000,000 microSTX)
- `close-date`: Block height when campaign ends
- `recipient`: Address to receive funds if successful

**Returns:** Venture ID

**Requirements:**
- Funding goal must be greater than 0
- Close date must be in the future

#### `close-venture`
Finalize a successful venture and distribute funds.

```clarity
(close-venture (venture-id uint))
```

**Requirements:**
- Caller must be founder or platform admin
- Venture must be active
- Funding goal must be met or exceeded
- Automatically deducts platform commission

#### `abort-venture`
Cancel an active venture before it's funded.

```clarity
(abort-venture (venture-id uint))
```

**Requirements:**
- Caller must be founder or platform admin
- Venture must be active and not fully funded

#### `process-refunds`
Batch refund all investors in a failed venture.

```clarity
(process-refunds (venture-id uint))
```

**Requirements:**
- Caller must be founder or platform admin
- Venture must be inactive and not fully funded
- Either deadline passed or goal not met

### For Investors

#### `invest-in-venture`
Contribute STX to a venture campaign.

```clarity
(invest-in-venture (venture-id uint) (amount uint))
```

**Parameters:**
- `venture-id`: ID of the venture to invest in
- `amount`: Investment amount in microSTX

**Requirements:**
- Amount must be greater than 0
- Venture must be active
- Campaign deadline must not have passed
- Automatically registers investor in venture's investor list

#### `claim-refund`
Claim refund for a failed venture investment.

```clarity
(claim-refund (venture-id uint))
```

**Requirements:**
- Caller must have invested in the venture
- Venture must be inactive and not fully funded
- Investor must have unclaimed funds

**Note:** There's a bug in this function - see Known Issues section.

### For Platform Admin

#### `update-commission-rate`
Modify the platform commission rate.

```clarity
(update-commission-rate (new-rate uint))
```

**Parameters:**
- `new-rate`: New rate in basis points (max 1000 = 10%)

**Requirements:**
- Caller must be platform admin
- Rate cannot exceed 10%

#### `emergency-halt-venture`
Immediately stop a venture campaign.

```clarity
(emergency-halt-venture (venture-id uint))
```

**Requirements:**
- Caller must be platform admin

## Read-Only Functions

### `get-venture`
Retrieve venture details by ID.

```clarity
(get-venture (venture-id uint))
```

### `get-investment`
Get investment details for a specific investor in a venture.

```clarity
(get-investment (venture-id uint) (investor principal))
```

### `get-investor-total`
Get total amount invested by an investor in a venture.

```clarity
(get-investor-total (venture-id uint) (investor principal))
```

### `get-venture-investors`
List all investors in a venture.

```clarity
(get-venture-investors (venture-id uint))
```

### `get-venture-counter`
Get the next venture ID to be assigned.

```clarity
(get-venture-counter)
```

### `get-commission-rate`
Get current platform commission rate.

```clarity
(get-commission-rate)
```

### `has-venture-expired`
Check if a venture's deadline has passed.

```clarity
(has-venture-expired (venture-id uint))
```

### `compute-commission`
Calculate commission for a given amount.

```clarity
(compute-commission (amount uint))
```

## Usage Examples

### Creating a Venture

```clarity
;; Launch a venture seeking 100 STX (100,000,000 microSTX)
;; Campaign ends at block height 150000
(contract-call? .venturepool launch-venture 
  "TechStartup" 
  "Revolutionary AI-powered widget for blockchain analytics"
  u100000000
  u150000
  'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

### Investing in a Venture

```clarity
;; Invest 5 STX (5,000,000 microSTX) in venture #1
(contract-call? .venturepool invest-in-venture u1 u5000000)
```

### Closing a Successful Venture

```clarity
;; After funding goal is met
(contract-call? .venturepool close-venture u1)
;; Transfers (raised-amount - commission) to recipient
;; Transfers commission to platform admin
```

### Processing Refunds for Failed Venture

```clarity
;; After deadline passes without reaching goal
(contract-call? .venturepool process-refunds u1)
;; Refunds all investors automatically
```

## Known Issues

### Critical Bug in `claim-refund`

The `claim-refund` function contains a critical bug on line 232:

```clarity
(map-delete investor-totals {venture-id: venture-id, contributor: tx-sender})
```

The map key uses `contributor` but the map is defined with `investor` as the key. This will cause the function to fail.

**Fix:**
```clarity
(map-delete investor-totals {venture-id: venture-id, investor: tx-sender})
```

### Minor Issue in `process-investor-refund`

The private function `process-investor-refund` references `venture-counter` instead of accepting the venture-id as a parameter, which may cause incorrect refund processing in batch operations.

## Security Considerations

1. **Investor Limit**: Each venture can have a maximum of 100 unique investors
2. **Commission Cap**: Platform commission is capped at 10% (1000 basis points)
3. **Time Locks**: Ventures cannot be closed before deadline unless goal is met
4. **Access Control**: Only founders or admins can abort/close ventures
5. **Escrow Safety**: Funds remain in contract until venture is successfully closed

## Gas Optimization Notes

- Investment aggregation reduces map operations
- Batch refund processing minimizes transaction overhead
- Read-only functions for off-chain queries

## Development Setup

### Prerequisites
- Clarinet CLI installed
- Stacks blockchain node (local or testnet)

### Testing
```bash
clarinet test
```

### Deployment
```bash
clarinet deploy --testnet
```