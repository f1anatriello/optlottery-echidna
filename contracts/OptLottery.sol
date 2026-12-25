pragma solidity ^0.8.22;

contract OptLottery {
mapping (address => bytes32) commits;
mapping (address => uint) reveals;
mapping (address => bool) complaints;
uint256 compCount;
address[] revealed;

uint256 startTime;
uint256 revealTime;
uint256 complainTime;
uint256 resolveTime;
uint256 endTime;
uint256 period;
address winner;

address[] participants;
mapping (address => bool) participantHasRevealed;

 constructor(uint p) {
  period = p;
  startTime = 0;
  endTime = 0;
  complainTime = 0;
  compCount = 0;
 }

function startLottery() public {
  require (startTime == 0);
  startTime = block.timestamp;
  revealTime = startTime+period;
  complainTime = revealTime+period;
  resolveTime = complainTime+period;
  endTime = resolveTime+period;
}

function commit(bytes32 y) public {
  require(startTime != 0, "Lottery has not started yet");
  require(block.timestamp < revealTime && block.timestamp >= startTime, "Commitment phase is not active");
  require(commits[msg.sender] == bytes32(0), "You have already committed a value");
  require(y != bytes32(0), "Commitment cannot be zero");
  commits[msg.sender] = y;
  participants.push(msg.sender);
}

function reveal(uint256 rev) public {
  require(block.timestamp >= revealTime && block.timestamp < complainTime, "Reveal phase is not active");
  require(commits[msg.sender] != bytes32(0), "You have not committed a value");
  require(!participantHasRevealed[msg.sender], "You have already revealed your value");
  revealed.push(msg.sender);
  reveals[msg.sender] = uint(rev);
  participantHasRevealed[msg.sender] = true;
}

function complain(address usr) public {
  require(block.timestamp >= complainTime && block.timestamp < resolveTime, "Complaint phase is not active");
  require(participantHasRevealed[usr], "The user has not revealed a value");
  uint rev = reveals[usr];
  if (keccak256(abi.encode(rev))!=commits[usr] && !complaints[usr]) {
    complaints[usr] = true;
    compCount++;
  }
}

function resolve(uint rev) public {
  require(block.timestamp >= resolveTime && block.timestamp < endTime, "Resolve phase is not active");
  require(complaints[msg.sender], "You have not been complained against");
  if (keccak256(abi.encode(rev))==commits[msg.sender]) {
    complaints[msg.sender] = false;
    reveals[msg.sender] = rev;
    compCount--;
  }
}

function endLottery() public {
  require(startTime != 0, "Lottery has not started yet");
  require(block.timestamp >= endTime, "End phase is not active");
  winner = address(0);
  uint n = revealed.length;
  if (compCount == 0 && n > 0) {
    uint total = 0;
    for (uint i = 0; i < n; i++)
      total = addmod(total, reveals[revealed[i]], n);
    winner = revealed[total];
  }

  for (uint i = 0; i < participants.length; i++) {
    delete commits[participants[i]];
    delete reveals[participants[i]];
    delete complaints[participants[i]];
    delete participantHasRevealed[participants[i]];
  }
  delete participants;
  delete revealed;

  compCount = 0;
  startTime = 0;
  revealTime = 0;
  complainTime = 0;
  resolveTime = 0;
  endTime = 0;
}

}
