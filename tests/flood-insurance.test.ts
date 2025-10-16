import { describe, expect, it, beforeEach } from "vitest";
import { Cl } from "@stacks/transactions";

const accounts = simnet.getAccounts();
const deployer = accounts.get("deployer")!;
const user1 = accounts.get("wallet_1")!;
const user2 = accounts.get("wallet_2")!;

describe("Flood Insurance Contract", () => {
  beforeEach(() => {
    // Set up initial risk zones before each test
    simnet.callPublicFn("flood-insurance", "set-risk-zone", [
      Cl.uint(1), // zone-id
      Cl.uint(2), // base-risk
      Cl.uint(1), // flood-history
      Cl.uint(4), // elevation-factor
      Cl.uint(3), // drainage-quality
    ], deployer);

    simnet.callPublicFn("flood-insurance", "set-risk-zone", [
      Cl.uint(2), // zone-id
      Cl.uint(4), // base-risk
      Cl.uint(3), // flood-history
      Cl.uint(2), // elevation-factor
      Cl.uint(2), // drainage-quality
    ], deployer);
  });

  describe("Risk Zone Management", () => {
    it("should allow contract owner to set risk zone data", () => {
      const response = simnet.callPublicFn("flood-insurance", "set-risk-zone", [
        Cl.uint(3),
        Cl.uint(3),
        Cl.uint(2),
        Cl.uint(3),
        Cl.uint(4),
      ], deployer);

      expect(response.result).toBeOk(Cl.bool(true));
    });

    it("should not allow non-owner to set risk zone data", () => {
      const response = simnet.callPublicFn("flood-insurance", "set-risk-zone", [
        Cl.uint(3),
        Cl.uint(3),
        Cl.uint(2),
        Cl.uint(3),
        Cl.uint(4),
      ], user1);

      expect(response.result).toBeErr(Cl.uint(1000)); // ERR-UNAUTHORIZED
    });

    it("should reject invalid risk levels", () => {
      const response = simnet.callPublicFn("flood-insurance", "set-risk-zone", [
        Cl.uint(4),
        Cl.uint(6), // Invalid risk level (> 5)
        Cl.uint(2),
        Cl.uint(3),
        Cl.uint(4),
      ], deployer);

      expect(response.result).toBeErr(Cl.uint(1006)); // ERR-INVALID-RISK-LEVEL
    });

    it("should retrieve risk zone data correctly", () => {
      const response = simnet.callReadOnlyFn("flood-insurance", "get-risk-zone", [
        Cl.uint(1)
      ], deployer);

      expect(response.result).toBeSome(Cl.tuple({
        "base-risk": Cl.uint(2),
        "flood-history": Cl.uint(1),
        "elevation-factor": Cl.uint(4),
        "drainage-quality": Cl.uint(3),
      }));
    });
  });

  describe("Risk Level Calculation", () => {
    it("should calculate risk level correctly for low-risk zone", () => {
      const response = simnet.callReadOnlyFn("flood-insurance", "calculate-risk-level", [
        Cl.uint(1), // Low-risk zone
        Cl.uint(500000) // Medium property value
      ], deployer);

      expect(response.result).toBeUint(3);
    });

    it("should calculate risk level correctly for high-risk zone", () => {
      const response = simnet.callReadOnlyFn("flood-insurance", "calculate-risk-level", [
        Cl.uint(2), // High-risk zone
        Cl.uint(1500000) // High property value
      ], deployer);

      expect(response.result).toBeUint(5);
    });

    it("should return default risk level for unknown zone", () => {
      const response = simnet.callReadOnlyFn("flood-insurance", "calculate-risk-level", [
        Cl.uint(999), // Non-existent zone
        Cl.uint(500000)
      ], deployer);

      expect(response.result).toBeUint(3); // Default medium risk
    });
  });

  describe("Premium Calculation", () => {
    it("should calculate premium correctly", () => {
      const response = simnet.callReadOnlyFn("flood-insurance", "calculate-premium", [
        Cl.uint(100000), // coverage amount
        Cl.uint(3), // medium risk level
        Cl.uint(4380) // 1 month duration
      ], deployer);

      // Expected: calculated premium based on formula
      expect(response.result).toBeUint(25000);
    });

    it("should enforce minimum premium", () => {
      const response = simnet.callReadOnlyFn("flood-insurance", "calculate-premium", [
        Cl.uint(1000), // very low coverage
        Cl.uint(1), // low risk
        Cl.uint(100) // short duration
      ], deployer);

      expect(response.result).toBeUint(1000); // Minimum premium
    });
  });

  describe("Policy Creation", () => {
    it("should create a new policy successfully", () => {
      const propertyValue = 500000;
      const coverageAmount = 400000;
      const zoneId = 1;
      const durationBlocks = 4380;

      const response = simnet.callPublicFn("flood-insurance", "create-policy", [
        Cl.uint(propertyValue),
        Cl.uint(coverageAmount),
        Cl.uint(zoneId),
        Cl.uint(durationBlocks),
      ], user1);

      expect(response.result).toBeOk(Cl.uint(1)); // First policy ID

      // Check that policy was stored correctly
      const policyResponse = simnet.callReadOnlyFn("flood-insurance", "get-policy", [
        Cl.uint(1)
      ], user1);

      expect(policyResponse.result).toBeSome(Cl.tuple({
        owner: Cl.principal(user1),
        "property-value": Cl.uint(propertyValue),
        "coverage-amount": Cl.uint(coverageAmount),
        premium: Cl.uint(100000), // Calculated premium
        "risk-level": Cl.uint(3),
        "start-block": Cl.uint(simnet.blockHeight),
        "duration-blocks": Cl.uint(durationBlocks),
        "is-active": Cl.bool(true),
      }));
    });

    it("should reject policy with coverage exceeding property value", () => {
      const response = simnet.callPublicFn("flood-insurance", "create-policy", [
        Cl.uint(100000), // property value
        Cl.uint(150000), // coverage exceeds property value
        Cl.uint(1),
        Cl.uint(4380),
      ], user1);

      expect(response.result).toBeErr(Cl.uint(1004)); // ERR-INSUFFICIENT-COVERAGE
    });

    it("should reject policy with zero coverage", () => {
      const response = simnet.callPublicFn("flood-insurance", "create-policy", [
        Cl.uint(100000),
        Cl.uint(0), // Zero coverage
        Cl.uint(1),
        Cl.uint(4380),
      ], user1);

      expect(response.result).toBeErr(Cl.uint(1003)); // ERR-INVALID-PREMIUM
    });
  });

  describe("Claim Filing", () => {
    beforeEach(() => {
      // Create a policy first
      simnet.callPublicFn("flood-insurance", "create-policy", [
        Cl.uint(500000),
        Cl.uint(400000),
        Cl.uint(1),
        Cl.uint(4380),
      ], user1);
    });

    it("should allow policy owner to file a claim", () => {
      const response = simnet.callPublicFn("flood-insurance", "file-claim", [
        Cl.uint(1), // policy-id
        Cl.uint(50000), // damage amount
      ], user1);

      expect(response.result).toBeOk(Cl.uint(1)); // First claim ID

      // Verify claim was stored
      const claimResponse = simnet.callReadOnlyFn("flood-insurance", "get-claim", [
        Cl.uint(1)
      ], user1);

      expect(claimResponse.result).toBeSome(Cl.tuple({
        "policy-id": Cl.uint(1),
        claimant: Cl.principal(user1),
        "damage-amount": Cl.uint(50000),
        "claim-block": Cl.uint(simnet.blockHeight),
        "is-processed": Cl.bool(false),
        "is-approved": Cl.bool(false),
        "payout-amount": Cl.uint(0),
      }));
    });

    it("should not allow non-policy owner to file claim", () => {
      const response = simnet.callPublicFn("flood-insurance", "file-claim", [
        Cl.uint(1),
        Cl.uint(50000),
      ], user2); // Different user

      expect(response.result).toBeErr(Cl.uint(1000)); // ERR-UNAUTHORIZED
    });

    it("should reject claim for non-existent policy", () => {
      const response = simnet.callPublicFn("flood-insurance", "file-claim", [
        Cl.uint(999), // Non-existent policy
        Cl.uint(50000),
      ], user1);

      expect(response.result).toBeErr(Cl.uint(1001)); // ERR-POLICY-NOT-FOUND
    });

    it("should reject zero damage amount", () => {
      const response = simnet.callPublicFn("flood-insurance", "file-claim", [
        Cl.uint(1),
        Cl.uint(0), // Zero damage
      ], user1);

      expect(response.result).toBeErr(Cl.uint(1003)); // ERR-INVALID-PREMIUM
    });
  });

  describe("Claim Processing", () => {
    beforeEach(() => {
      // Create policy and file claim
      simnet.callPublicFn("flood-insurance", "create-policy", [
        Cl.uint(500000),
        Cl.uint(400000),
        Cl.uint(1),
        Cl.uint(4380),
      ], user1);

      simnet.callPublicFn("flood-insurance", "file-claim", [
        Cl.uint(1),
        Cl.uint(50000),
      ], user1);
    });

    it("should allow contract owner to approve claim", () => {
      const response = simnet.callPublicFn("flood-insurance", "process-claim", [
        Cl.uint(1), // claim-id
        Cl.bool(true), // approved
      ], deployer);

      expect(response.result).toBeOk(Cl.uint(50000)); // Payout amount

      // Verify claim was updated
      const claimResponse = simnet.callReadOnlyFn("flood-insurance", "get-claim", [
        Cl.uint(1)
      ], deployer);

      expect(claimResponse.result).toBeSome(Cl.tuple({
        "policy-id": Cl.uint(1),
        claimant: Cl.principal(user1),
        "damage-amount": Cl.uint(50000),
        "claim-block": Cl.uint(simnet.blockHeight - 1),
        "is-processed": Cl.bool(true),
        "is-approved": Cl.bool(true),
        "payout-amount": Cl.uint(50000),
      }));
    });

    it("should allow contract owner to reject claim", () => {
      const response = simnet.callPublicFn("flood-insurance", "process-claim", [
        Cl.uint(1),
        Cl.bool(false), // rejected
      ], deployer);

      expect(response.result).toBeOk(Cl.uint(0)); // No payout

      const claimResponse = simnet.callReadOnlyFn("flood-insurance", "get-claim", [
        Cl.uint(1)
      ], deployer);

      expect(claimResponse.result).toBeSome(Cl.tuple({
        "policy-id": Cl.uint(1),
        claimant: Cl.principal(user1),
        "damage-amount": Cl.uint(50000),
        "claim-block": Cl.uint(simnet.blockHeight - 1),
        "is-processed": Cl.bool(true),
        "is-approved": Cl.bool(false),
        "payout-amount": Cl.uint(0),
      }));
    });

    it("should not allow non-owner to process claims", () => {
      const response = simnet.callPublicFn("flood-insurance", "process-claim", [
        Cl.uint(1),
        Cl.bool(true),
      ], user1);

      expect(response.result).toBeErr(Cl.uint(1000)); // ERR-UNAUTHORIZED
    });

    it("should cap payout at coverage amount", () => {
      // File a large claim
      simnet.callPublicFn("flood-insurance", "file-claim", [
        Cl.uint(1),
        Cl.uint(500000), // Exceeds coverage
      ], user1);

      const response = simnet.callPublicFn("flood-insurance", "process-claim", [
        Cl.uint(2), // Second claim
        Cl.bool(true),
      ], deployer);

      expect(response.result).toBeOk(Cl.uint(400000)); // Capped at coverage amount
    });

    it("should not allow processing same claim twice", () => {
      // Process claim first time
      simnet.callPublicFn("flood-insurance", "process-claim", [
        Cl.uint(1),
        Cl.bool(true),
      ], deployer);

      // Try to process again
      const response = simnet.callPublicFn("flood-insurance", "process-claim", [
        Cl.uint(1),
        Cl.bool(false),
      ], deployer);

      expect(response.result).toBeErr(Cl.uint(1005)); // ERR-CLAIM-ALREADY-PROCESSED
    });
  });

  describe("Policy Management", () => {
    beforeEach(() => {
      simnet.callPublicFn("flood-insurance", "create-policy", [
        Cl.uint(500000),
        Cl.uint(400000),
        Cl.uint(1),
        Cl.uint(4380),
      ], user1);
    });

    it("should allow policy owner to cancel policy", () => {
      const response = simnet.callPublicFn("flood-insurance", "cancel-policy", [
        Cl.uint(1)
      ], user1);

      expect(response.result).toBeOk(Cl.bool(true));

      // Verify policy is inactive
      const activeResponse = simnet.callReadOnlyFn("flood-insurance", "is-policy-active", [
        Cl.uint(1)
      ], user1);

      expect(activeResponse.result).toBeBool(false);
    });

    it("should not allow non-owner to cancel policy", () => {
      const response = simnet.callPublicFn("flood-insurance", "cancel-policy", [
        Cl.uint(1)
      ], user2);

      expect(response.result).toBeErr(Cl.uint(1000)); // ERR-UNAUTHORIZED
    });

    it("should check policy active status correctly", () => {
      const activeResponse = simnet.callReadOnlyFn("flood-insurance", "is-policy-active", [
        Cl.uint(1)
      ], user1);

      expect(activeResponse.result).toBeBool(true);
    });
  });

  describe("Contract Statistics", () => {
    it("should track contract statistics correctly", () => {
      // Create a few policies
      simnet.callPublicFn("flood-insurance", "create-policy", [
        Cl.uint(500000),
        Cl.uint(400000),
        Cl.uint(1),
        Cl.uint(4380),
      ], user1);

      simnet.callPublicFn("flood-insurance", "create-policy", [
        Cl.uint(300000),
        Cl.uint(250000),
        Cl.uint(2),
        Cl.uint(4380),
      ], user2);

      // File and process a claim
      simnet.callPublicFn("flood-insurance", "file-claim", [
        Cl.uint(1),
        Cl.uint(50000),
      ], user1);

      simnet.callPublicFn("flood-insurance", "process-claim", [
        Cl.uint(1),
        Cl.bool(true),
      ], deployer);

      const statsResponse = simnet.callReadOnlyFn("flood-insurance", "get-contract-stats", [], deployer);

      expect(statsResponse.result).toStrictEqual(Cl.tuple({
        "total-policies": Cl.uint(2),
        "total-claims-paid": Cl.uint(50000),
        "next-policy-id": Cl.uint(3),
        "next-claim-id": Cl.uint(2),
      }));
    });
  });

  describe("User Policy Tracking", () => {
    it("should track user policies correctly", () => {
      // Create multiple policies for same user
      simnet.callPublicFn("flood-insurance", "create-policy", [
        Cl.uint(500000),
        Cl.uint(400000),
        Cl.uint(1),
        Cl.uint(4380),
      ], user1);

      simnet.callPublicFn("flood-insurance", "create-policy", [
        Cl.uint(300000),
        Cl.uint(250000),
        Cl.uint(2),
        Cl.uint(4380),
      ], user1);

      const userPoliciesResponse = simnet.callReadOnlyFn("flood-insurance", "get-user-policies", [
        Cl.principal(user1)
      ], user1);

      expect(userPoliciesResponse.result).toBeSome(Cl.tuple({
        "policy-ids": Cl.list([Cl.uint(1), Cl.uint(2)])
      }));
    });
  });
});