import KeelJSONSchema

// spec/jsonrpc/README.md, Tools: the two tool methods, the same in both eras.
extension MCPServer {
  // The result of a tool method, or nil for a method that is not one or a server with no tool.
  func tool(method: String, params: [String: JSON]) throws(Refusal) -> [String: JSON]? {
    guard !tools.isEmpty else { return nil }
    switch method {
    case "tools/list": return try list(params)
    case "tools/call": return try call(params)
    default: return nil
    }
  }

  // The page at the cursor, or the first page without one.
  func list(_ params: [String: JSON]) throws(Refusal) -> [String: JSON] {
    var start = 0
    switch params["cursor"] {
    case nil, .null?: break
    case .string(let cursor)?:
      guard let pageSize, let position = Self.position(cursor), position < tools.count,
        position % pageSize == 0
      else { throw Self.memberInvalid("cursor") }
      start = position
    default: throw Self.memberInvalid("cursor")
    }
    let end = pageSize.map { min(start + $0, tools.count) } ?? tools.count
    var result: [String: JSON] = ["tools": .array(tools[start..<end].map(\.listing))]
    if end < tools.count { result["nextCursor"] = .string(String(end)) }
    return result
  }

  // The position a cursor names: decimal digits with no sign and no leading zero, so never 0.
  static func position(_ cursor: String) -> Int? {
    guard let first = cursor.utf8.first, first != UInt8(ascii: "0"),
      cursor.utf8.allSatisfy({ (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0) })
    else { return nil }
    return Int(cursor)
  }

  // The checks before dispatch, in the contract's order, then the tool's answer.
  func call(_ params: [String: JSON]) throws(Refusal) -> [String: JSON] {
    guard case .string(let name)? = params["name"] else { throw Self.memberInvalid("name") }
    // Registered names are ASCII, and String equality is canonical equivalence, under which a
    // name such as U+212A would match "K": only an ASCII name is looked up, so a match is exact.
    guard name.utf8.allSatisfy({ $0 < 0x80 }), let position = positions[name] else {
      throw Refusal(fault: .toolUnknown, data: .object(["name": .string(name)]))
    }
    let arguments: [String: JSON]
    switch params["arguments"] {
    case nil, .null?: arguments = [:]
    case .object(let members)?: arguments = members
    default: throw Self.memberInvalid("arguments")
    }
    let tool = tools[position]
    do {
      try tool.input.validate(.object(arguments))
    } catch {
      throw Refusal(fault: .argumentsInvalid, data: .object(["pointer": .string(error.pointer)]))
    }
    let answer = tool.handler(MCPToolCall(name: name, arguments: arguments))
    if !answer.isError {
      do {
        try tool.output.validate(.object(answer.structuredContent))
      } catch {
        throw Refusal(fault: .answerInvalid, data: .object(["pointer": .string(error.pointer)]))
      }
    }
    return answer.result
  }

  static func memberInvalid(_ member: String) -> Refusal {
    Refusal(fault: .paramsMemberInvalid, data: .object(["member": .string(member)]))
  }
}
