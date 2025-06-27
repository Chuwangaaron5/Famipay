# 👨‍👩‍👧‍👦 Famipay - Remittance Co-op DAO

A decentralized autonomous organization (DAO) for family groups to manage pooled funds and handle remittances through collective decision-making.

## 🚀 Features

- **Family Group Creation**: Create and manage family groups with multiple members
- **Pooled Contributions**: Members contribute STX to a shared family fund
- **Democratic Remittances**: Propose and vote on remittance requests
- **Transparent Governance**: All decisions require majority consensus
- **Secure Fund Management**: Smart contract controls fund releases

## 🏗️ Contract Overview

The Famipay smart contract enables families to:
- Pool their resources together
- Make collective decisions on fund usage
- Send remittances to recipients through democratic voting
- Maintain transparent financial records

## 📋 Usage Instructions

### 1. Creating a Family Group 👨‍👩‍👧‍👦

```clarity
(contract-call? .Famipay create-family "The Smith Family")
```

### 2. Joining an Existing Family 🤝

```clarity
(contract-call? .Famipay join-family u1)
```

### 3. Contributing to Family Fund 💰

```clarity
(contract-call? .Famipay contribute u1000000)
```

### 4. Creating a Remittance Proposal 📝

```clarity
(contract-call? .Famipay create-remittance-proposal 'SP1RECIPIENT123... u500000 "Monthly support for grandma")
```

### 5. Voting on Proposals 🗳️

```clarity
;; Vote in favor
(contract-call? .Famipay vote-on-proposal u1 true)

;; Vote against
(contract-call? .Famipay vote-on-proposal u1 false)
```

### 6. Executing Approved Proposals ✅

```clarity
(contract-call? .Famipay execute-proposal u1)
```

### 7. Leaving a Family Group 👋

```clarity
(contract-call? .Famipay leave-family)
```

## 🔍 Read-Only Functions

### Get Family Information
```clarity
(contract-call? .Famipay get-family-info u1)
```

### Get Member Information
```clarity
(contract-call? .Famipay get-member-info u1 'SP1MEMBER123...)
```

### Get Proposal Details
```clarity
(contract-call? .Famipay get-proposal-info u1)
```

### Check if Proposal Passed
```clarity
(contract-call? .Famipay is-proposal-passed u1)
```

## 🎯 How It Works

1. **Family Creation**: A family admin creates a group and becomes the first member
2. **Member Onboarding**: Other family members join the group
3. **Fund Pooling**: Members contribute STX to build the family fund
4. **Proposal System**: Any member can propose a remittance
5. **Democratic Voting**: Members vote on proposals (majority wins)
6. **Automatic Execution**: Approved proposals are executed automatically

## ⚙️ Technical Details

- **Language**: Clarity Smart Contract
- **Blockchain**: Stacks
- **Voting Mechanism**: Simple majority (>50% of members)
- **Proposal Expiry**: 144 blocks (~24 hours)
- **Fund Security**: Smart contract custody with multi-sig-like governance

## 🛡️ Security Features

- Only family members can vote on proposals
- Proposals require majority consensus
- Time-limited voting periods
- Immutable transaction records
- Automatic fund release upon approval

## 🧪 Testing

Run the test suite with:
```bash
clarinet test
```

## 📜 License

MIT License - feel free to use and modify for your family's needs!

## 💡 Contributing

We welcome contributions! Please feel free to submit pull requests or open issues.


