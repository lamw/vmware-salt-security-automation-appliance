packer {
  required_plugins {
    vsphere = {
      source  = "github.com/vmware/vsphere"
      version = "= 2.5.1"
    }
  }
}

variable "vcenter_password" {
  type      = string
  sensitive = true
}

variable "vcenter_insecure" {
  type    = bool
  default = true
}

variable "build_id" {
  type    = string
  default = ""
  validation {
    condition     = var.build_id == "" || can(regex("^[a-z0-9]([a-z0-9-]{0,29}[a-z0-9])?$", var.build_id))
    error_message = "Use a lowercase DNS label fragment of up to 31 characters."
  }
}

variable "root_ssh_public_key_file" {
  type = string
}

variable "root_ssh_private_key_file" {
  type      = string
  sensitive = true
}

variable "rhel_iso" {
  type = string
}

variable "rhel_iso_checksum" {
  type = string
}

variable "rhel_datastore_iso" {
  type    = string
  default = ""
}

variable "vcenter_server" {
  type    = string
  default = "vc01.vcf.lab"
}

variable "vcenter_username" {
  type    = string
  default = "administrator@vsphere.local"
}

variable "datacenter" {
  type    = string
  default = "VCF-Datacenter"
}

variable "cluster" {
  type    = string
  default = "VCF-Mgmt-Cluster"
}

variable "resource_pool" {
  type    = string
  default = ""
}

variable "datastore" {
  type    = string
  default = "nfs"
}

variable "build_network" {
  type    = string
  default = "DVPG_FOR_WORKLOADS"
}

variable "salt_installer_archive" {
  type = string
}

variable "salt_minion_bundle" {
  type = string
}

variable "salt_raas_version" {
  type    = string
  default = "8.18.4-25875225"
  validation {
    condition     = can(regex("^[0-9]+([.][0-9]+)+-[0-9]+$", var.salt_raas_version))
    error_message = "Use a RaaS release and build number, such as 8.18.4-25875225."
  }
}

variable "salt_bundle_version" {
  type    = string
  default = "3008.5"
  validation {
    condition     = can(regex("^[0-9]+([.][0-9]+)+$", var.salt_bundle_version))
    error_message = "Use a dotted Salt bundle version, such as 3008.5."
  }
}

locals {
  appliance_version = "1.0"
  appliance_name    = "vmware-salt-security-automation-appliance-v${local.appliance_version}"
  ova_name          = "${local.appliance_name}.ova"
  build_name        = var.build_id == "" ? local.appliance_name : "${local.appliance_name}-${var.build_id}"
  project_dir       = abspath("${path.root}/..")
  hostname          = replace(local.appliance_name, ".", "-")
  export_dir        = "${local.project_dir}/.build/exports/${local.build_name}"
  vm_notes          = "VMware Salt Security Automation Appliance Version: v${local.appliance_version}\nSalt RaaS Version: ${var.salt_raas_version}\nSalt Bundle Version: ${var.salt_bundle_version}"
  dvd_label         = "RHEL-8-10-0-BaseOS-x86_64"
}

source "vsphere-iso" "salt_master" {
  vcenter_server       = var.vcenter_server
  username             = var.vcenter_username
  password             = var.vcenter_password
  insecure_connection  = var.vcenter_insecure
  datacenter           = var.datacenter
  cluster              = var.cluster
  resource_pool        = var.resource_pool
  datastore            = var.datastore
  vm_name              = local.build_name
  notes                = local.vm_notes
  guest_os_type        = "rhel8_64Guest"
  firmware             = "efi"
  CPUs                 = 8
  RAM                  = 16384
  disk_controller_type = ["pvscsi"]

  storage {
    disk_size             = 40960
    disk_thin_provisioned = true
  }

  network_adapters {
    network      = var.build_network
    network_card = "e1000e"
  }

  iso_paths    = var.rhel_datastore_iso == "" ? [] : [var.rhel_datastore_iso]
  iso_url      = var.rhel_datastore_iso == "" ? abspath(pathexpand(var.rhel_iso)) : null
  iso_checksum = var.rhel_datastore_iso == "" ? var.rhel_iso_checksum : null
  cd_label     = "OEMDRV"
  cd_content = {
    "ks.cfg" = templatefile(abspath("${path.root}/rhel8.ks.pkrtpl.hcl"), {
      hostname       = local.hostname
      ssh_public_key = trimspace(file(abspath(pathexpand(var.root_ssh_public_key_file))))
    })
  }
  boot_order = "disk,cdrom"
  boot_wait  = "5s"
  boot_command = [
    "c<wait>",
    "linuxefi /images/pxeboot/vmlinuz inst.stage2=hd:LABEL=${local.dvd_label} inst.ks=hd:LABEL=OEMDRV:/ks.cfg ip=dhcp<enter>",
    "initrdefi /images/pxeboot/initrd.img<enter>",
    "boot<enter>"
  ]

  communicator         = "ssh"
  ssh_username         = "root"
  ssh_private_key_file = abspath(pathexpand(var.root_ssh_private_key_file))
  ssh_timeout          = "40m"
  shutdown_command     = "rm -f /root/.ssh/authorized_keys /etc/ssh/ssh_host_* && systemctl poweroff"
  destroy              = true
  remove_cdrom         = true
  remote_cache_cleanup = true

  export {
    output_directory = local.export_dir
    name             = local.appliance_name
    manifest         = "none"
  }
}

build {
  sources = ["source.vsphere-iso.salt_master"]

  provisioner "shell" {
    inline = ["install -d -m 0700 /opt/vcf-salt/staging"]
  }

  provisioner "file" {
    source      = abspath(pathexpand(var.salt_installer_archive))
    destination = "/opt/vcf-salt/staging/installer.tar.gz"
  }

  provisioner "file" {
    source      = abspath(pathexpand(var.salt_minion_bundle))
    destination = "/opt/vcf-salt/staging/minion-bundle.tar"
  }

  provisioner "file" {
    sources = [
      "${local.project_dir}/scripts/firstboot.py",
      "${local.project_dir}/scripts/install-salt-master.sh",
      "${local.project_dir}/files/systemd/vcf-salt-firstboot.service",
    ]
    destination = "/opt/vcf-salt/staging/"
  }

  provisioner "shell" {
    script           = "${local.project_dir}/scripts/stage-appliance.sh"
    environment_vars = ["RHEL_DVD_LABEL=${local.dvd_label}"]
  }

  post-processors {
    post-processor "shell-local" {
      inline = [<<-SHELL
        set -eu
        mkdir -p '${local.project_dir}/output'
        if ! python3 '${local.project_dir}/scripts/package-ova.py' '${local.export_dir}/${local.appliance_name}.ovf' '${local.project_dir}/output/${local.ova_name}' '${local.appliance_version}' --notes '${local.vm_notes}' --publication-state '${local.project_dir}/.build/ova-history'; then
          recovery=$(mktemp -d '${local.project_dir}/.build/failed-export.XXXXXX')
          mv -- '${local.export_dir}' "$recovery/"
          printf 'OVA packaging failed. Export saved under %s\n' "$recovery" >&2
          exit 1
        fi
        rm -r -- '${local.export_dir}'
      SHELL
      ]
    }

    post-processor "artifice" {
      files = ["${local.project_dir}/output/${local.ova_name}"]
    }
  }
}
