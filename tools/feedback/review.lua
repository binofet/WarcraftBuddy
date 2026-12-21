-- Offline only. Emit action IDs with the corresponding decision review bucket.
for line in io.lines(arg[1]) do
    local id, split, policy, version, source, map, role, opportunity, hp, action, y =
        line:match("^(%S+)\t(%S+)\t(%S+)\t(%S+)\t(%S+)\t(%S+)\t(%S+)\t(%S+)\t(%S+)\t(%S+)\t([01?])$")
    assert(id)
    local bucket = ({["0"]="failure", ["1"]="success", ["?"]="censored"})[y]
    print(id, split, policy, version, source, map, role, opportunity, hp, action, bucket)
end
