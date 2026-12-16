# VMware Salt Security Automation Appliance

Build a single-node VMware Salt Security Automation OVA for proof-of-concept and non-production deployments on x86-64 vSphere. Packer installs Red Hat Enterprise Linux (RHEL) 8.10 from your ISO and stages the OS dependencies, VMware Salt 8.18.4 installer, and Salt 3008.5 minion bundles. On first boot, the appliance installs the Salt master, local minion, RaaS, PostgreSQL, and Valkey. [VMware Salt single-node deployment](https://techdocs.broadcom.com/us/en/vmware-cis/other/vmware-salt/8-18/using-vmware-salt/installation-for-administrators-and-deployment/vcf-salt-installation-overview/single-node-deployment-install.html)

The appliance uses 8 vCPUs, 16 GiB RAM, and a 40 GiB thin-provisioned disk. RHEL 8 requires at least 10 GiB of installation space. The PoC disk also accommodates the staged Salt files, PostgreSQL data, and logs. [Red Hat installation requirements](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/8/html-single/interactively_installing_rhel_from_installation_media/index)

> Disclaimer: This is for education and learning purposes and is not officially supported by Broadcom 

## Requirements

- **Build host** needs Packer, Python 3.9 or later, OpenSSH (`ssh-keygen`), and xorriso or another ISO authoring tool supported by Packer. It also needs access to vCenter Server and SSH access to the temporary build VM.
- **Build VM** needs DHCP and access to PyPI to download the Python wheels used for Windows minion deployment.
- **Build inputs** include a RHEL 8.10 or 9.8 x86-64 installation ISO, the [VMware Salt 8.18.4 installer for EL8, and the Salt 3008.5 minion bundle](https://support.broadcom.com/group/ecx/productfiles?subFamily=VMware%20Salt&displayGroup=VMware%20Salt&release=8.18.4&os=&servicePk=548976&language=EN).
- **Deployed appliance** needs a static IPv4 configuration. First boot uses the staged RPMs and Python wheels.

## Build

1. Edit [config/build.pkrvars.hcl](config/build.pkrvars.hcl). For a fresh checkout, copy [config/build.pkrvars.hcl.example](config/build.pkrvars.hcl.example) to that path and set mode `0600`. Git ignores the local configuration file.
2. Set `rhel_iso`, `salt_installer_archive`, and `salt_minion_bundle` to the three required files. Use absolute paths or paths relative to the project, such as `artifacts/rhel-8.10-x86_64-dvd.iso`. Set `rhel_iso_checksum` to `sha256:<digest>`. To reuse an installation ISO already on the datastore, set `rhel_datastore_iso`.
3. Set `vcenter_password` and any vSphere target overrides in the same file. Set `vcenter_insecure = false` to enable vCenter TLS certificate verification.
4. Run `./build.sh`. It creates the build-only SSH key, initializes Packer, validates the template, and builds the OVA. Run `./build.sh --validate` to check the configuration without vCenter credentials.

The default output is `output/vmware-salt-security-automation-appliance-v1.0.ova`. Packer deletes the temporary vSphere VM after exporting it. Packer stages the OVF and VMDK in `.build/exports/` and removes that export after publishing the OVA. If packaging fails, Packer's post-processing script saves the export under `.build/failed-export.*` for a retry. Set `build_id` to give a separate build VM and its export directory a unique suffix. The deployed VM Notes show the appliance, RaaS, and minion bundle versions. Update `salt_raas_version` and `salt_bundle_version` if you change those artifacts. A successful rebuild archives the previous OVA under a timestamped filename in `.build/ova-history/`. The `output/` directory receives only the final OVA.

`packer/` contains the image template and Kickstart, `scripts/` contains provisioning and packaging code, `files/` contains guest files, and `manual/` contains the OVF property template.

## Deploy and verify

1. Deploy `vmware-salt-security-automation-appliance-v1.0.ova` in vCenter Server, map the network adapter, and fill out the **Networking**, **OS Credentials**, and **Salt Configuration** properties.

   ![Networking properties in the OVF deployment wizard](screenshots/screenshot-1.png)

   Set the RHEL root password and the Salt OS user credentials. The Salt OS username defaults to `salt` and can use sudo through the `wheel` group. The optional SSH public key grants SSH access as root.

   ![OS Credentials properties in the OVF deployment wizard](screenshots/screenshot-2.png)

   Set the password for the RaaS `root` account using the character rules shown in the deployment wizard. If you supply a license key, first boot submits it to the authenticated RaaS API and verifies that the license is active. [Broadcom license installation](https://techdocs.broadcom.com/us/en/vmware-cis/other/vmware-salt/8-18/using-vmware-salt/installation-for-administrators-and-deployment/post-installation-task-list/install-a-license-key.html)

   ![Salt Configuration properties in the OVF deployment wizard](screenshots/screenshot-3.png)

2. Power on the VM and press **Alt+F2** in the VM console to watch first-boot progress on tty2.

   ![First-boot progress on tty2](screenshots/screenshot-4.png)

   Press **Alt+F1** to return to the login prompt. You can also follow progress with `sudo journalctl -fu vcf-salt-firstboot.service`. For installer details, sign in and use sudo to read `/var/log/vcf-salt-install.log`.

3. When the console reports that the Salt UI is ready, open the HTTPS URL for the configured FQDN. First boot can take several minutes.

   ![VMware Salt sign-in page](screenshots/screenshot-5.png)

   Check **Reports → Licenses** for the supplied license. If you left the key blank, the appliance uses the trial license.

   ![Licenses report in VMware Salt](screenshots/screenshot-6.png)

For additional configuration, see the [VMware Salt post-installation documentation](https://techdocs.broadcom.com/us/en/vmware-cis/other/vmware-salt/8-18/using-vmware-salt/installation-for-administrators-and-deployment/post-installation-task-list.html).
