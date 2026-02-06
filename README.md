# ShellDB

shellDB is a project that uses shell scripting to implement a database management system that utilizes the underlying file system to store databases and tables and provide an intuative interface to manage and manipulate stored data


## Features

### Main Menu
- Create Database
- List Databases
- Connect to Database
- Drop Database

### Database Menu (tables operations)
- Create Table
- List Tables
- Drop Table
- Insert into Table
- Select From Table
- Delete From Table
- Update Table
- run sql queries

## Requirements
- Linux / Unix-based operating system
- Bash shell
- Basic GNU utilities (`awk`, `sed`, `cut`, etc.)
- `dialog` for TUI version

## Installation
1. Clone or download the project files.
2. Ensure the main script has execution permission:
   ```bash
   chmod +x DBMS.bash
   ```
3. install `dialog` on your system for TUI :**(optional)**

    * Debian, Ubuntu, or Mint (APT-based systems):
    
        ```bash
        sudo apt update
        sudo apt install dialog
        ```
        If the package is not found, you may need to enable the universe repository first using `sudo add-apt-repository universe` followed by `sudo apt update`.

    * RHEL, CentOS, or Fedora (YUM/DNF-based systems):

        ```bash
        sudo dnf install dialog
        # or for older systems:
        sudo yum install dialog
        ```
    * Arch Linux (Pacman-based systems):
        ```bash
        sudo pacman -S dialog
        ```
4. Run the application:
    ```bash
    ./DBMS.bash
    
    # or
    
    ./DBMS_tui.bash # for the TUI interface
    ```
    
    

## Usage

* The application starts with a main menu.

* Users interact by choosing menu options via the terminal.

### using sql statements:
#### available sql statments are:
* `select [(*)|<column_name>[,<column_name>]*] from <table_name> [where <condition>]?`
    - using * for select selects all columns from table
    - not providing a where condition will display all rows 

* `insert into <table_name> (<column_name>,[,<column_name>]*) values (<val>[,<val>]*)`
    - the order of values correspond to the order of columns you provide in the command

* `update <table_name> set <column_name>=<val> where <condition>`

* `delete from <table_name> where <condition>`

* `drop <table_name>`

* `create <table_name> (<col_name>:<type>[,<col_name>:<type>]*) primary_key <col_name>`
    - \<type> has to be from supported types (i.e. number and string)

* `list`
    - lists all available tables in a database

* `info <table_name>`
    - displays the metadata of the table

## Data Storage Model

* Database → Directory

* Table → File

* Metadata → Stored as table header (e.g., column names, datatypes, primary key)

## Table Rules

* Columns are defined with datatypes during table creation.

* Datatypes are validated during insert and update operations.

* One column must be defined as a Primary Key.

* Primary key uniqueness is enforced during insertion.

## Limitations

* No support for indexing 
* Only two data types are supported (string and number)
* no join operations among tables are supported