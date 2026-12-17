printf 'Lab cleanup failed. Check the errors above.\n' >&2
        exit 1
    fi
    exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# Create two isolated network stacks and a switch with no physical uplink.
ip netns add "$namespace_a"
namespace_a_created=true
ip netns add "$namespace_b"
namespace_b_created=true
ovs-vsctl --timeout=5 add-br "$bridge"
bridge_created=true
ip link set "$bridge" up

connect_namespace() {
    local namespace=$1 host_port=$2 address=$3

    # A veth pair acts like a cable. Keep one end on the host for OVS and
    # create the other end as eth0 inside the namespace.
    ip link add "$host_port" type veth peer name eth0 netns "$namespace"
    ip link set "$host_port" up

    # Access ports put untagged traffic from each namespace into VLAN 10.
    ovs-vsctl --timeout=5 add-port "$bridge" "$host_port" vlan_mode=access tag=10

    # Give the endpoint an address on the shared subnet and bring its links up.
    ip -n "$namespace" link set lo up
    ip -n "$namespace" address add "$address" dev eth0
    ip -n "$namespace" link set eth0 up
}

connect_namespace "$namespace_a" v10-a-host 192.0.2.1/24
connect_namespace "$namespace_b" v10-b-host 192.0.2.2/24

# Show the VLAN configuration, then verify that traffic crosses the bridge.
ovs-vsctl --timeout=5 --columns=name,vlan_mode,tag list Port v10-a-host v10-b-host
printf '\nPinging 192.0.2.2 from %s on VLAN 10\n' "$namespace_a"
ip netns exec "$namespace_a" ping -n -c 3 -W 2 192.0.2.2
