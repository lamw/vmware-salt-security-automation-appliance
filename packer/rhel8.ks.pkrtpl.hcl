#version=RHEL8
text
cdrom
eula --agreed
firstboot --disable
lang en_US.UTF-8
keyboard us
timezone UTC --utc
network --bootproto=dhcp --device=link --activate --hostname=${hostname}
rootpw --lock
sshkey --username=root "${ssh_public_key}"
selinux --enforcing
firewall --enabled --service=ssh,https --port=4505:tcp,4506:tcp
services --enabled=sshd,vmtoolsd,firewalld
zerombr
clearpart --all --initlabel --drives=sda
autopart --type=lvm
reboot

%packages
@^minimal-environment
open-vm-tools
openssh-server
firewalld
%end
