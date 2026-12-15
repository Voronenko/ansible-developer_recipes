init:
	pipenv install --python 3
update-from-requirements:
	pipenv install -r ./molecule/requirements-dev.txt

# Poetry-based flow (Ubuntu 26.04 test pipeline). Requires: poetry install.
lint:
	poetry run yamllint .
	poetry run ansible-lint

molecule-libvirt:
	poetry run molecule test -s default

molecule-libvirt-converge:
	poetry run molecule converge -s default

molecule-docker:
	ansible-galaxy collection install community.docker
	poetry run molecule test -s docker

vagrant-login:
	poetry run molecule login -s default

vagrant-up:
	vagrant up

vagrant-provision:
	vagrant provision
