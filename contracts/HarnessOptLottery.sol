pragma solidity ^0.8.22;

import "./OptLottery.sol";

contract Player {
    OptLottery internal lottery;
    uint256 public secret;

    constructor(OptLottery l) {
        lottery = l;
    }

    function commitNumber(uint256 x) external {
        lottery.commit(keccak256(abi.encode(x)));
        secret = x;
    }

    function revealNumber(uint256 y) external {
        lottery.reveal(y);
    }

    function resolveNumber(uint256 y) external {
        lottery.resolve(y);
    }
}

contract OptLotteryTest is OptLottery {
    enum Phase { Idle, Commit, Reveal, Complaint, Resolve, End }

    event Violation(string reason);

    uint256 constant PERIOD = 20;
    uint256 constant N_PLAYERS = 3;

    Player[N_PLAYERS] internal players;
    address[N_PLAYERS + 3] internal everyone;

    constructor() OptLottery(PERIOD) {
        for (uint256 i = 0; i < players.length; i++) {
            players[i] = new Player(this);
            everyone[i] = address(players[i]);
        }
        everyone[players.length] = address(0x10000);
        everyone[players.length + 1] = address(0x20000);
        everyone[players.length + 2] = address(0x30000);
    }

    function check(bool ok, string memory reason) internal {
        if (!ok) {
            emit Violation(reason);
            assert(false);
        }
    }

    function player(uint8 who) internal view returns (Player) {
        return players[who % players.length];
    }

    function phase() internal view returns (Phase) {
        if (startTime == 0) return Phase.Idle;
        if (block.timestamp < revealTime) return Phase.Commit;
        if (block.timestamp < complainTime) return Phase.Reveal;
        if (block.timestamp < resolveTime) return Phase.Complaint;
        if (block.timestamp < endTime) return Phase.Resolve;
        return Phase.End;
    }

    function isOpeningCorrect(address u) internal view returns (bool) {
        return keccak256(abi.encode(reveals[u])) == commits[u];
    }

    function countInRevealed(address u) internal view returns (uint256 count) {
        for (uint256 i = 0; i < revealed.length; i++) {
            if (revealed[i] == u) {
                count++;
            }
        }
    }

    function countFlagged() internal view returns (uint256 count) {
        for (uint256 i = 0; i < everyone.length; i++) {
            if (complaints[everyone[i]]) {
                count++;
            }
        }
    }

    function act_commit(uint8 who, uint256 x) public {
        player(who).commitNumber(x);
    }

    function act_commitAll(uint256[N_PLAYERS] memory xs) public {
        for (uint256 i = 0; i < players.length; i++) {
            try players[i].commitNumber(xs[i]) {} catch {}
        }
    }

    function act_reveal(uint8 who) public {
        Player p = player(who);
        p.revealNumber(p.secret());
    }

    function act_revealAll() public {
        for (uint256 i = 0; i < players.length; i++) {
            try players[i].revealNumber(players[i].secret()) {} catch {}
        }
    }

    function act_revealWrong(uint8 who, uint256 y) public {
        Player p = player(who);
        require(y != p.secret());
        p.revealNumber(y);
    }

    function act_complain(uint256 i) public {
        require(revealed.length > 0);
        complain(revealed[i % revealed.length]);
    }

// -----------------------------------------------------------------------------------------------------------

    function p01_commit_only_in_commit_phase(uint8 who, uint256 x) public {
        require(phase() != Phase.Commit);
        try player(who).commitNumber(x) {
            check(false, "Error, commit can be done only in the commit phase");
        } catch {}
    }

    function p02_commit_only_once(uint8 who, uint256 x) public {
        Player p = player(who);
        require(commits[address(p)] != bytes32(0));
        try p.commitNumber(x) {
            check(false, "Error, a player can commit only once");
        } catch {}
    }

    function p03_reveal_only_in_reveal_phase(uint8 who, uint256 y) public {
        require(phase() != Phase.Reveal);
        try player(who).revealNumber(y) {
            check(false, "Error, reveal can be done only in the reveal phase");
        } catch {}
    }

    function p04_reveal_only_after_commit(uint8 who, uint256 y) public {
        Player p = player(who);
        require(commits[address(p)] == bytes32(0));
        try p.revealNumber(y) {
            check(false, "Error, only a player who committed can reveal");
        } catch {}
    }

    function p05_reveal_only_once(uint8 who) public {
        Player p = player(who);
        require(countInRevealed(address(p)) > 0);
        try p.revealNumber(p.secret()) {
            check(false, "Error, a player can reveal only once");
        } catch {}
    }

    function p06_complain_only_in_complaint_phase(address usr) public {
        require(phase() != Phase.Complaint);
        try this.complain(usr) {
            check(false, "Error, complaints can be filed only in the complaint phase");
        } catch {}
    }

    function p07_honest_player_cannot_be_flagged(uint256 i) public {
        require(revealed.length > 0);
        address usr = revealed[i % revealed.length];
        require(isOpeningCorrect(usr));
        bool flaggedBefore = complaints[usr];
        uint256 countBefore = compCount;
        try this.complain(usr) {} catch {}
        check(complaints[usr] == flaggedBefore && compCount == countBefore, "Error, a player with a correct opening was flagged");
    }

    function p08_complain_only_against_revealers(address usr) public {
        require(countInRevealed(usr) == 0);
        uint256 countBefore = compCount;
        try this.complain(usr) {} catch {}
        check(!complaints[usr] && compCount == countBefore, "Error, a player who never revealed was flagged");
    }

    function p09_resolve_only_in_resolve_phase(uint8 who) public {
        Player p = player(who);
        require(phase() != Phase.Resolve);
        try p.resolveNumber(p.secret()) {
            check(false, "Error, resolve can be done only in the resolve phase");
        } catch {}
    }

    function p10_only_flagged_can_resolve(uint8 who) public {
        Player p = player(who);
        require(!complaints[address(p)]);
        try p.resolveNumber(p.secret()) {
            check(false, "Error, only a flagged player can resolve");
        } catch {}
    }

    function p11_end_only_in_end_phase() public {
        require(phase() != Phase.End);
        try this.endLottery() {
            check(false, "Error, the lottery can be ended only in the end phase");
        } catch {}
    }

    function p12_no_winner_with_pending_complaints() public {
        require(phase() == Phase.End && countFlagged() > 0);
        try this.endLottery() {
            check(winner == address(0), "Error, a winner was declared with unresolved complaints");
        } catch {}
    }

    function p13_lottery_must_always_close() public {
        require(phase() == Phase.End);
        try this.endLottery() {
            check(phase() == Phase.Idle, "Error, the lottery was not reset after closing");
        } catch {
            check(false, "Error, the lottery cannot be closed in the end phase");
        }
    }

    function i1_compCount_matches_complaints() public {
        check(compCount == countFlagged(), "Error, compCount does not match the number of flagged players");
    }

    function i2_start_lottery_is_clean() public {
        if (phase() != Phase.Idle) {
            return;
        }
        check(revealTime == 0 && complainTime == 0 && resolveTime == 0 && endTime == 0, "Error, phase times not reset after the lottery");
        check(revealed.length == 0 && compCount == 0, "Error, round data not reset after the lottery");
        for (uint256 i = 0; i < everyone.length; i++) {
            check(commits[everyone[i]] == bytes32(0), "Error, a commitment survived the end of the round");
            check(reveals[everyone[i]] == 0, "Error, an opening survived the end of the round");
            check(!complaints[everyone[i]], "Error, a complaint survived the end of the round");
        }
    }

    function i3_phases_are_ordered() public {
        if (phase() == Phase.Idle) {
            return;
        }
        check(revealTime == startTime + period && complainTime == revealTime + period && resolveTime == complainTime + period && endTime == resolveTime + period, "Error, phase times are not in order");
    }

    function i4_no_duplicate_participants() public {
        for (uint256 i = 0; i < everyone.length; i++) {
            check(countInRevealed(everyone[i]) <= 1, "Error, a player appears more than once in revealed");
        }
    }
}
