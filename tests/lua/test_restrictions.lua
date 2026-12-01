local ns, T, stub = ...
local R = ns.Restrictions

T.eq(R.Safe(42), 42, "a plain value passes through")
T.nilish(R.Safe(stub.secret(42)), "a secret value is withheld from logic")
T.nilish(R.Safe(nil), "nil stays nil")

stub.restricted = false
T.eq(R.AnyActive(), false, "no restriction when none is active")
T.eq(R.CanScan(), true, "scanning allowed when unrestricted")

stub.restricted = true
T.ok(R.AnyActive(), "a restriction is reported")
T.eq(R.CanScan(), false, "scanning refused under restriction")
stub.restricted = false

local scrubbed = R.Scrub({
    plain = 1,
    secret = stub.secret(99),
    nested = { ok = 2, bad = stub.secret(3) },
})
T.eq(scrubbed.plain, 1, "plain values survive scrubbing")
T.nilish(scrubbed.secret, "a secret never reaches SavedVariables")
T.eq(scrubbed.nested.ok, 2, "nested plain values survive")
T.nilish(scrubbed.nested.bad, "nested secrets are removed")
