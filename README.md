# 🌊 Flood Risk Insurance Smart Contract

A decentralized flood insurance system built on the Stacks blockchain using Clarity smart contracts.

## 🏠 Overview

This smart contract provides a comprehensive flood insurance platform that allows:
- 🏘️ Property owners to purchase flood insurance policies
- 🗺️ Risk zone management based on flood probability
- 💰 Premium calculation based on coverage amount and risk level
- 📋 Claims filing and processing system
- ⚡ Policy management (extend, cancel, check status)

## 🎯 Key Features

### 🛡️ Insurance Policies
- Purchase policies with customizable coverage amounts
- Risk-based premium calculation
- Policy extension capabilities
- Automatic expiry tracking

### 🌍 Risk Zone System
- 4 predefined risk levels: Low, Medium, High, Extreme
- Zone-specific premium rates and coverage limits
- Property-to-zone mapping system

### 📄 Claims Management
- File claims against active policies
- Admin approval/denial system
- Batch claim processing
- Damage assessment and payout

### 💼 Administrative Functions
- Emergency policy suspension
- Risk zone updates
- Fund withdrawal capabilities
- Contract statistics tracking

### 🏆 Policyholder Rewards System
- Earn loyalty points for purchasing and maintaining policies
- Tiered rewards system: Bronze, Silver, Gold, Platinum
- Points-based premium discounts up to 20%
- Streak bonuses for claim-free periods
- Point redemption for policy discounts

## 🚀 Quick Start

### Prerequisites
- [Clarinet](https://docs.hiro.so/clarinet) installed
- Stacks wallet for testing

### Installation
```bash
git clone <repository-url>
cd Flood-Risk-Insurance
clarinet check
```

## 📖 Usage Instructions

### 1️⃣ Initialize Risk Zones & Reward Tiers (Admin Only)
```clarity
(contract-call? .Flood-Risk-Insurance initialize-zones)
(contract-call? .Flood-Risk-Insurance initialize-reward-tiers)
```

### 2️⃣ Set Property Risk Zone (Admin Only)
```clarity
(contract-call? .Flood-Risk-Insurance set-property-zone "123 Main St" u2)
```

### 3️⃣ Get Premium Quote
```clarity
(contract-call? .Flood-Risk-Insurance get-premium-quote "123 Main St" u100000 u1440)
```

### 4️⃣ Purchase Insurance Policy
```clarity
(contract-call? .Flood-Risk-Insurance purchase-policy "123 Main St" u100000 u1440)
```

### 5️⃣ File a Claim
```clarity
(contract-call? .Flood-Risk-Insurance file-claim u1 u50000 "Basement flooding due to storm")
```

### 6️⃣ Check Policy Status
```clarity
(contract-call? .Flood-Risk-Insurance get-policy-expiry-status u1)
```

### 7️⃣ Check Reward Points & Redeem Discounts
```clarity
(contract-call? .Flood-Risk-Insurance get-user-rewards tx-sender)
(contract-call? .Flood-Risk-Insurance redeem-points-for-discount u100 u1)
```

## 🏗️ Risk Zones

| Zone ID | Risk Level | Base Premium Rate | Max Coverage |
|---------|------------|------------------|--------------|
| 1 | 🟢 Low Risk | 100 | 1,000,000 STX |
| 2 | 🟡 Medium Risk | 200 | 750,000 STX |
| 3 | 🟠 High Risk | 400 | 500,000 STX |
| 4 | 🔴 Extreme Risk | 800 | 250,000 STX |

## 🏆 Reward Tiers

| Tier | Name | Min Points | Discount % | Bonus Multiplier |
|------|------|------------|------------|------------------|
| 1 | 🥉 Bronze | 0 | 5% | 1x |
| 2 | 🥈 Silver | 1,000 | 10% | 2x |
| 3 | 🥇 Gold | 2,500 | 15% | 3x |
| 4 | 💎 Platinum | 5,000 | 20% | 4x |

## 📊 Contract Functions

### Public Functions
- `initialize-zones()` - Set up initial risk zones
- `initialize-reward-tiers()` - Set up reward tier system
- `set-property-zone(address, zone-id)` - Assign property to risk zone
- `purchase-policy(address, coverage, duration)` - Buy insurance policy (automatically awards points)
- `file-claim(policy-id, amount, description)` - Submit damage claim
- `approve-claim(claim-id, amount)` - Approve claim payout
- `deny-claim(claim-id)` - Reject claim
- `cancel-policy(policy-id)` - Cancel policy with refund
- `extend-policy(policy-id, blocks)` - Extend policy duration
- `update-risk-zone(zone-id, name, rate, max)` - Update zone parameters
- `withdraw-funds(amount, recipient)` - Withdraw contract funds
- `emergency-pause-all-policies()` - Emergency stop all policies
- `batch-approve-claims(claim-ids, amounts)` - Approve multiple claims
- `redeem-points-for-discount(points, policy-id)` - Use points for policy discounts
- `update-claim-free-streak(user)` - Update user's claim-free streak (admin only)

### Read-Only Functions
- `get-policy(policy-id)` - Get policy details
- `get-claim(claim-id)` - Get claim information
- `get-risk-zone(zone-id)` - Get zone configuration
- `get-property-zone(address)` - Get property's risk zone
- `get-premium-quote(address, coverage, duration)` - Calculate premium
- `is-policy-active(policy-id)` - Check if policy is active
- `get-contract-balance()` - Get contract STX balance
- `get-contract-stats()` - Get contract statistics
- `can-file-claim(policy-id)` - Check if user can file claim
- `get-zone-statistics(zone-id)` - Get zone statistics
- `get-policy-expiry-status(policy-id)` - Get policy expiry details
- `get-user-rewards(user)` - Get user's reward points and tier info
- `get-reward-tier(tier-id)` - Get reward tier configuration
- `get-redemption-history(user)` - Get user's point redemption history

## 🧪 Testing

Run the test suite:
```bash
npm install
npm test
```

Check contract syntax:
```bash
clarinet check
```

## 🔐 Security Features

- Owner-only administrative functions
- Policy ownership verification
- Active policy validation
- Coverage limits enforcement
- Balance checks before transfers

## 📈 Contract Statistics

The contract tracks:
- 💰 Total premiums collected
- 🏦 Total claims paid out
- 📊 Current contract balance
- 📄 Policy and claim counters

## 📜 License

This project is open source and available under the MIT License.
