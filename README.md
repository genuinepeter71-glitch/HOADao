## Overview

HOADao is a blockchain-based governance system designed for homeowners associations and residential communities. It provides transparent, immutable, and secure voting mechanisms for community decisions, fee management, and member participation through tokenized ownership representation.

## Core Features

### Member Management
- Register property owners with verified ownership stakes
- Track voting power based on property ownership percentages
- Manage member status and participation rights
- Support for multiple property ownership scenarios

### Proposal System
- Create proposals for community decisions (maintenance, rules, budgets)
- Configurable voting periods and quorum requirements
- Multiple proposal types: standard, urgent, budgetary
- Proposal lifecycle management (active, passed, rejected, executed)

### Tokenized Voting
- One token equals one percentage point of ownership
- Weighted voting based on property stakes
- Transparent vote tracking and audit trails
- Support for both yes/no and abstain options

### Treasury Management
- Collect and track HOA fees on-chain
- Automated fee calculations based on ownership percentages
- Transparent fund allocation for approved proposals
- Fee payment history and delinquency tracking

### Governance Controls
- Admin functions for critical operations
- Emergency proposal capabilities
- Quorum enforcement for valid voting
- Time-locked execution for passed proposals

## Technical Architecture

Built entirely in Clarity for the Stacks blockchain, the smart contract ensures:
- Immutable voting records
- Transparent decision-making processes
- Secure fund management
- Decentralized governance without external dependencies

## Use Cases

- Monthly maintenance budget approvals
- Community rule amendments
- Capital improvement projects
- Special assessment authorizations
- Vendor selection and contracts
- Common area renovation decisions

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Node.js and npm
- Basic understanding of Clarity smart contracts

### Installation

```bash
clarinet check
clarinet test
```

### Configuration

The contract is configured in `Clarinet.toml` with appropriate network settings for development, testnet, and mainnet deployments.

## Contract Functions

### Public Functions
- `register-member`: Register new property owners
- `create-proposal`: Submit governance proposals
- `cast-vote`: Vote on active proposals
- `execute-proposal`: Execute passed proposals
- `pay-fees`: Submit HOA fee payments
- `update-member-stake`: Adjust ownership percentages

### Read-Only Functions
- `get-member-info`: Retrieve member details and voting power
- `get-proposal-details`: View proposal information and status
- `get-vote-status`: Check voting progress and results
- `get-treasury-balance`: View available community funds
- `get-quorum-requirement`: Calculate required participation
- `check-voting-eligibility`: Verify member voting rights

## Security Considerations

- Only registered members can vote
- Proposal execution requires quorum achievement
- Admin functions are protected with authorization checks
- Fee payments are tracked with immutable records
- No external contract dependencies to minimize attack surface

## Development

```bash
# Run syntax check
clarinet check

# Run tests
clarinet test

# Start local development environment
clarinet integrate
```

## License

MIT License - Community governance for the blockchain era.
